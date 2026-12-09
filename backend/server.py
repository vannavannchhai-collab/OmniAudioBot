import os
import time
import re
import shutil
import subprocess
import tempfile
import threading
import logging
from urllib.parse import urlparse, parse_qs, quote_plus, quote
from flask import Flask, request, jsonify, Response, send_file
import yt_dlp
import requests

logging.basicConfig(level=logging.INFO)
app = Flask(__name__)

URL_REGEX = re.compile(r"^https?://", re.IGNORECASE)
TRACK_CACHE = {}
STREAM_URL_CACHE = {}
HTTP_SESSION = requests.Session()

PIPED_INSTANCES = [
    "https://pipedapi.kavin.rocks",
    "https://pipedapi.moomoo.me",
]

INVIDIOUS_INSTANCES = [
    "https://inv.nadeko.net",
    "https://invidious.nerdvpn.de",
    "https://yt.artemislena.eu",
]


def get_cookiefile():
    raw_cookies = os.getenv("YOUTUBE_COOKIES", "").strip()
    if not raw_cookies:
        return None
    cleaned = raw_cookies.replace("\r\n", "\n").strip() + "\n"
    if not cleaned.startswith("# Netscape"):
        cleaned = "# Netscape HTTP Cookie File\n" + cleaned
    cookie_path = os.path.join(tempfile.gettempdir(), "yt_cookies.txt")
    with open(cookie_path, "w", encoding="utf-8") as f:
        f.write(cleaned)
    return cookie_path


def wrap_proxy_if_needed(stream_url: str, public_base: str = "") -> str:
    if not stream_url or not public_base:
        return stream_url
    low = stream_url.lower()
    if any(k in low for k in ["googlevideo.com", "tiktokcdn", "fbcdn.net", "cdninstagram"]):
        return f"{public_base.rstrip('/')}/api/proxy?url={quote(stream_url, safe='')}"
    return stream_url


def detect_platform(url_or_extractor: str) -> str:
    low = (url_or_extractor or "").lower()
    if "youtube" in low or "youtu.be" in low:
        return "YouTube"
    if "tiktok" in low:
        return "TikTok"
    if "soundcloud" in low:
        return "SoundCloud"
    if "facebook" in low or "fb.watch" in low:
        return "Facebook"
    if "instagram" in low:
        return "Instagram"
    return "Direct"


def extract_youtube_id(url: str):
    parsed = urlparse(url.strip())
    host = (parsed.hostname or "").lower()
    if "youtu.be" in host:
        vid = parsed.path.strip("/").split("/")[0]
        return vid or None
    if "youtube.com" in host:
        if parsed.path.startswith("/shorts/") or parsed.path.startswith("/live/"):
            parts = [p for p in parsed.path.split("/") if p]
            return parts[1] if len(parts) > 1 else None
        qs = parse_qs(parsed.query)
        return qs.get("v", [None])[0]
    return None


def clean_search_title(title: str) -> str:
    s = re.sub(r"\[[^\]]*\]|\([^\)]*\)", " ", title or "")
    s = re.sub(r"#\S+", " ", s)
    s = s.split("|")[0].split("//")[0]
    s = re.sub(r"\s+", " ", s).strip(" -–—|")
    return s


def youtube_oembed_title(url: str):
    try:
        r = requests.get(
            f"https://www.youtube.com/oembed?url={quote_plus(url)}&format=json",
            timeout=6,
        )
        if r.status_code == 200:
            data = r.json()
            title = clean_search_title(data.get("title") or "")
            author = (data.get("author_name") or "").strip()
            return title, author
    except Exception as exc:
        logging.warning("oEmbed failed: %s", exc)
    return None, None


def pytubefix_fetch_video(url: str):
    try:
        from pytubefix import YouTube
        for client in ("IOS", "ANDROID", "WEB"):
            try:
                yt = YouTube(url, client=client)
                stream = yt.streams.get_audio_only() or yt.streams.filter(progressive=True).first()
                if stream and stream.url:
                    vid = yt.video_id or extract_youtube_id(url) or str(abs(hash(url)))
                    track = {
                        "id": vid,
                        "title": yt.title or "YouTube Audio",
                        "artist": yt.author or "YouTube",
                        "platform": "YouTube",
                        "duration": float(yt.length or 0),
                        "thumbnailURL": yt.thumbnail_url,
                        "streamURL": stream.url,
                        "webpageURL": url,
                    }
                    TRACK_CACHE[vid] = track
                    return [track]
            except Exception as inner_exc:
                logging.warning("pytubefix (%s) failed: %s", client, inner_exc)
    except ImportError:
        pass
    return []


def innertube_fetch_video(video_id: str):
    try:
        endpoint = "https://www.youtube.com/youtubei/v1/player?prettyPrint=false"
        payload = {
            "videoId": video_id,
            "context": {
                "client": {
                    "clientName": "IOS",
                    "clientVersion": "19.45.4",
                    "deviceMake": "Apple",
                    "deviceModel": "iPhone16,2",
                    "osName": "iPhone",
                    "osVersion": "18.0.0.22A3354",
                    "hl": "en",
                    "gl": "US",
                }
            },
        }
        headers = {
            "Content-Type": "application/json",
            "User-Agent": "com.google.ios.youtube/19.45.4 (iPhone16,2; U; CPU iOS 18_0 like Mac OS X)",
        }
        r = requests.post(endpoint, json=payload, headers=headers, timeout=10)
        if r.status_code != 200:
            return []
        data = r.json()
        streaming = data.get("streamingData") or {}
        formats = streaming.get("adaptiveFormats") or streaming.get("formats") or []
        audio_formats = [
            f for f in formats
            if "audio" in (f.get("mimeType") or "").lower() and f.get("url")
        ]
        if not audio_formats:
            return []
        m4a = [f for f in audio_formats if "mp4" in (f.get("mimeType") or "").lower()]
        chosen = (m4a or audio_formats)[-1]
        details = data.get("videoDetails") or {}
        thumbs = ((details.get("thumbnail") or {}).get("thumbnails")) or []
        thumb_url = thumbs[-1].get("url") if thumbs else f"https://i.ytimg.com/vi/{video_id}/hqdefault.jpg"
        track = {
            "id": video_id,
            "title": details.get("title") or "YouTube Audio",
            "artist": details.get("author") or "YouTube",
            "platform": "YouTube",
            "duration": float(details.get("lengthSeconds") or 0),
            "thumbnailURL": thumb_url,
            "streamURL": chosen["url"],
            "webpageURL": f"https://www.youtube.com/watch?v={video_id}",
        }
        TRACK_CACHE[video_id] = track
        return [track]
    except Exception as exc:
        logging.warning("InnerTube fallback failed: %s", exc)
        return []


def piped_fetch_video(video_id: str):
    for base in PIPED_INSTANCES:
        try:
            r = requests.get(f"{base}/streams/{video_id}", timeout=6)
            if r.status_code != 200:
                continue
            data = r.json()
            audio_streams = data.get("audioStreams") or []
            if not audio_streams:
                continue
            m4a = [s for s in audio_streams if "mp4" in (s.get("mimeType") or "").lower() or "m4a" in (s.get("format") or "").lower()]
            chosen = (m4a or audio_streams)[-1]
            stream_url = chosen.get("url")
            if not stream_url:
                continue
            track = {
                "id": video_id,
                "title": data.get("title") or "YouTube Audio",
                "artist": data.get("uploader") or "YouTube",
                "platform": "YouTube",
                "duration": float(data.get("duration") or 0),
                "thumbnailURL": data.get("thumbnailUrl"),
                "streamURL": stream_url,
                "webpageURL": f"https://www.youtube.com/watch?v={video_id}",
            }
            TRACK_CACHE[video_id] = track
            return [track]
        except Exception as exc:
            logging.warning("Piped instance %s failed: %s", base, exc)
    return []


def invidious_fetch_video(video_id: str):
    for base in INVIDIOUS_INSTANCES:
        try:
            r = requests.get(f"{base}/api/v1/videos/{video_id}", timeout=6)
            if r.status_code != 200:
                continue
            data = r.json()
            adaptive = data.get("adaptiveFormats") or []
            audio_formats = [
                f for f in adaptive
                if "audio" in (f.get("type") or "").lower() and f.get("url")
            ]
            if not audio_formats:
                continue
            m4a = [f for f in audio_formats if "mp4" in (f.get("type") or "").lower()]
            chosen = (m4a or audio_formats)[-1]
            thumbs = data.get("videoThumbnails") or []
            thumb_url = thumbs[0].get("url") if thumbs else f"https://i.ytimg.com/vi/{video_id}/hqdefault.jpg"
            track = {
                "id": video_id,
                "title": data.get("title") or "YouTube Audio",
                "artist": data.get("author") or "YouTube",
                "platform": "YouTube",
                "duration": float(data.get("lengthSeconds") or 0),
                "thumbnailURL": thumb_url,
                "streamURL": chosen["url"],
                "webpageURL": f"https://www.youtube.com/watch?v={video_id}",
            }
            TRACK_CACHE[video_id] = track
            return [track]
        except Exception as exc:
            logging.warning("Invidious instance %s failed: %s", base, exc)
    return []


def pick_best_audio_url(entry: dict):
    formats = entry.get("formats") or []
    direct_m4a = [
        f for f in formats
        if f.get("url") and f.get("acodec") not in (None, "none")
        and f.get("vcodec") in (None, "none")
        and (f.get("ext") == "m4a" or "mp4" in (f.get("ext") or ""))
        and "m3u8" not in (f.get("protocol") or "").lower()
        and "m3u8" not in (f.get("url") or "").lower()
    ]
    if direct_m4a:
        return direct_m4a[-1]["url"]
    m4a_audio = [
        f for f in formats
        if f.get("url") and f.get("acodec") not in (None, "none")
        and f.get("vcodec") in (None, "none")
        and (f.get("ext") == "m4a" or "mp4" in (f.get("ext") or ""))
    ]
    if m4a_audio:
        return m4a_audio[-1]["url"]
    any_audio = [
        f for f in formats
        if f.get("url") and f.get("acodec") not in (None, "none")
        and f.get("vcodec") in (None, "none")
    ]
    if any_audio:
        return any_audio[-1]["url"]
    muxed = [
        f for f in formats
        if f.get("url") and f.get("acodec") not in (None, "none")
    ]
    if muxed:
        return muxed[-1]["url"]
    non_sb = [
        f for f in formats
        if f.get("url") and "storyboard" not in (f.get("format_id") or "").lower()
        and f.get("ext") != "mhtml"
    ]
    if non_sb:
        return non_sb[-1]["url"]
    return entry.get("url")


def ytdlp_extract(target: str, original_query: str, clients=None, use_cookies=True):
    cookie_file = get_cookiefile() if use_cookies else None
    ydl_opts = {
        "quiet": True,
        "no_warnings": True,
        "skip_download": True,
        "extract_flat": False,
        "noplaylist": True,
        "nocheckcertificate": True,
        "geo_bypass": True,
        "remote_components": ["ejs:github"],
    }
    if cookie_file:
        ydl_opts["cookiefile"] = cookie_file
    if clients:
        ydl_opts["extractor_args"] = {"youtube": {"player_client": clients}}

    tracks = []
    with yt_dlp.YoutubeDL(ydl_opts) as ydl:
        info = ydl.extract_info(target, download=False)
        entries = info.get("entries") if isinstance(info, dict) and "entries" in info else [info]

        for entry in entries:
            if not entry:
                continue
            stream_url = pick_best_audio_url(entry)
            if not stream_url:
                continue

            track_id = str(entry.get("id") or abs(hash(stream_url)))
            track = {
                "id": track_id,
                "title": entry.get("title") or "Unknown Audio",
                "artist": entry.get("uploader") or entry.get("channel") or "Unknown Artist",
                "platform": detect_platform(entry.get("extractor") or entry.get("webpage_url") or original_query),
                "duration": float(entry.get("duration") or 0),
                "thumbnailURL": entry.get("thumbnail"),
                "streamURL": stream_url,
                "webpageURL": entry.get("webpage_url") or original_query,
            }
            TRACK_CACHE[track_id] = track
            tracks.append(track)
    return tracks


def piped_search(query: str, limit: int = 6):
    for base in PIPED_INSTANCES:
        try:
            r = requests.get(f"{base}/search?q={quote_plus(query)}&filter=music_songs", timeout=6)
            if r.status_code != 200:
                r = requests.get(f"{base}/search?q={quote_plus(query)}&filter=videos", timeout=6)
            if r.status_code != 200:
                continue
            items = (r.json() or {}).get("items") or []
            tracks = []
            for item in items[:limit]:
                url_part = item.get("url") or ""
                vid = url_part.split("v=")[-1].split("&")[0] if "v=" in url_part else ""
                if not vid:
                    continue
                resolved = innertube_fetch_video(vid) or piped_fetch_video(vid)
                if resolved:
                    tracks.extend(resolved)
                if len(tracks) >= limit:
                    break
            if tracks:
                return tracks
        except Exception as exc:
            logging.warning("Piped search %s failed: %s", base, exc)
    return []


def soundcloud_search(query: str, limit: int = 5):
    try:
        return ytdlp_extract(f"scsearch{limit}:{query}", query, use_cookies=False)
    except Exception as exc:
        logging.warning("SoundCloud search failed: %s", exc)
        return []



def ytdlp_flat_search(query: str, limit: int = 12, offset: int = 0):
    cookie_file = get_cookiefile()
    ydl_opts = {
        "quiet": True,
        "no_warnings": True,
        "skip_download": True,
        "extract_flat": "in_playlist",
        "nocheckcertificate": True,
        "geo_bypass": True,
    }
    if cookie_file:
        ydl_opts["cookiefile"] = cookie_file

    results = []
    fetch_total = max(limit + offset, limit)
    with yt_dlp.YoutubeDL(ydl_opts) as ydl:
        info = ydl.extract_info(f"ytsearch{fetch_total}:{query}", download=False)
        entries = list(info.get("entries") or [])
        for entry in entries[offset:offset + limit]:
            if not entry:
                continue
            vid = str(entry.get("id") or "").strip()
            if not vid:
                continue
            thumb = entry.get("thumbnail")
            if not thumb and entry.get("thumbnails"):
                thumb = entry["thumbnails"][-1].get("url")
            if not thumb and re.fullmatch(r"[A-Za-z0-9_-]{11}", vid):
                thumb = f"https://i.ytimg.com/vi/{vid}/hqdefault.jpg"
            results.append({
                "id": vid,
                "title": entry.get("title") or "YouTube Audio",
                "artist": entry.get("uploader") or entry.get("channel") or "YouTube",
                "platform": "YouTube",
                "duration": float(entry.get("duration") or 0),
                "thumbnailURL": thumb,
                "webpageURL": entry.get("url") if str(entry.get("url") or "").startswith("http") else f"https://www.youtube.com/watch?v={vid}",
            })
    return results


def resolve_raw_youtube_stream(video_id: str) -> str:
    now = time.time()
    cached = STREAM_URL_CACHE.get(video_id)
    if cached and (now - cached[1]) < 3600:
        return cached[0]

    yt_url = f"https://www.youtube.com/watch?v={video_id}"
    attempts = [
        (["mweb"], True),
        (["web_safari", "tv_embedded"], True),
        (["android_vr", "ios"], False),
    ]
    raw_url = None
    for clients, use_cookies in attempts:
        try:
            res = ytdlp_extract(yt_url, yt_url, clients=clients, use_cookies=use_cookies)
            if res and res[0].get("streamURL"):
                raw_url = res[0]["streamURL"]
                break
        except Exception as exc:
            logging.warning("Lazy stream resolve (%s) failed for %s: %s", clients, video_id, exc)

    if not raw_url:
        fallback = pytubefix_fetch_video(yt_url) or innertube_fetch_video(video_id) or piped_fetch_video(video_id) or invidious_fetch_video(video_id)
        if fallback and fallback[0].get("streamURL"):
            raw_url = fallback[0]["streamURL"]

    if raw_url:
        STREAM_URL_CACHE[video_id] = (raw_url, now)
    return raw_url



def prewarm_streams_bg(video_ids):
    def _worker():
        time.sleep(2.0)
        for vid in video_ids[:1]:
            if vid and vid not in STREAM_URL_CACHE:
                try:
                    resolve_raw_youtube_stream(vid)
                except Exception:
                    pass
    threading.Thread(target=_worker, daemon=True).start()


def stream_proxied_url(target_url: str, as_download: bool = False):
    req_headers = {
        "User-Agent": "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1",
    }
    if "Range" in request.headers:
        req_headers["Range"] = request.headers["Range"]

    r = HTTP_SESSION.get(target_url, headers=req_headers, stream=True, timeout=(15, 60))
    if r.status_code in (403, 410):
        r.close()
        return None

    resp_headers = {
        "Accept-Ranges": "bytes",
        "Content-Type": r.headers.get("Content-Type", "audio/mp4"),
    }
    if as_download:
        resp_headers["Content-Disposition"] = 'attachment; filename="omniaudio.m4a"'
    for h in ("Content-Length", "Content-Range"):
        if h in r.headers:
            resp_headers[h] = r.headers[h]

    return Response(
        r.iter_content(chunk_size=65536 if as_download else 16384),
        status=r.status_code,
        headers=resp_headers,
    )


def extract_tracks(query: str, platform: str = "all", limit: int = 12, offset: int = 0, public_base: str = ""):
    is_url = bool(URL_REGEX.match(query.strip()))
    target = query.strip()
    if not is_url and platform != "soundcloud" and public_base:
        try:
            flat_items = ytdlp_flat_search(target, limit=limit, offset=offset)
            if flat_items:
                fast_tracks = []
                base = public_base.rstrip("/")
                for idx, item in enumerate(flat_items):
                    vid = item["id"]
                    stream_url = f"{base}/api/stream/{vid}"
                    if idx == 0 and offset == 0:
                        raw_url = resolve_raw_youtube_stream(vid)
                        if raw_url:
                            stream_url = wrap_proxy_if_needed(raw_url, public_base)
                    item["streamURL"] = stream_url
                    TRACK_CACHE[vid] = item
                    fast_tracks.append(item)
                if offset == 0 and len(fast_tracks) > 1:
                    prewarm_streams_bg([t["id"] for t in fast_tracks[1:4]])
                return False, fast_tracks
        except Exception as flat_exc:
            logging.warning("Fast flat search failed, falling back: %s", flat_exc)

    if not is_url:
        if platform == "soundcloud":
            target = f"scsearch{limit}:{target}"
        else:
            target = f"ytsearch{limit}:{target}"

    tracks = []
    yt_err = None

    attempts = [
        (["mweb"], True),
        (["web_safari", "tv_embedded"], True),
        (["android_vr", "ios"], False),
    ]
    for clients, use_cookies in attempts:
        try:
            tracks = ytdlp_extract(target, query, clients=clients, use_cookies=use_cookies)
            if tracks:
                break
        except Exception as exc:
            yt_err = exc
            logging.warning("yt-dlp attempt (%s, cookies=%s) failed: %s", clients, use_cookies, exc)

    if not tracks:
        if is_url:
            vid = extract_youtube_id(query)
            if vid:
                tracks = (
                    pytubefix_fetch_video(query)
                    or innertube_fetch_video(vid)
                    or piped_fetch_video(vid)
                    or invidious_fetch_video(vid)
                )
                if not tracks:
                    clean_title, author = youtube_oembed_title(query)
                    for candidate in [clean_title, f"{clean_title} {author}".strip() if clean_title and author else None]:
                        if candidate:
                            tracks = soundcloud_search(candidate, limit=3)
                            if tracks:
                                break
        else:
            tracks = soundcloud_search(query, limit=min(limit, 5)) or piped_search(query, limit=min(limit, 5))

    if not tracks and yt_err:
        raise yt_err

    if public_base:
        for t in tracks:
            t["streamURL"] = wrap_proxy_if_needed(t["streamURL"], public_base)

    return is_url, tracks


def get_public_base():
    proto = request.headers.get("X-Forwarded-Proto", "https")
    host = request.headers.get("Host", "")
    if host:
        return f"{proto}://{host}"
    return request.host_url.rstrip("/")


@app.route("/", methods=["GET"])
def health():
    raw_cookies = os.getenv("YOUTUBE_COOKIES", "").strip()
    return jsonify({
        "status": "ok",
        "service": "OmniAudio Bot Backend",
        "cookies_loaded": bool(raw_cookies),
        "cookies_lines": len(raw_cookies.splitlines()) if raw_cookies else 0,
        "deno_installed": bool(shutil.which("deno")),
        "node_installed": bool(shutil.which("node")),
        "ffmpeg_installed": bool(shutil.which("ffmpeg")),
        "yt_dlp_version": getattr(yt_dlp.version, "__version__", "unknown"),
    })


@app.route("/api/debug", methods=["GET"])
def debug_resolve():
    q = (request.args.get("q") or "https://youtu.be/ViN56jSwtfU").strip()
    raw_cookies = os.getenv("YOUTUBE_COOKIES", "").strip()
    report = {
        "query": q,
        "cookies_loaded": bool(raw_cookies),
        "cookies_lines": len(raw_cookies.splitlines()) if raw_cookies else 0,
        "deno_installed": bool(shutil.which("deno")),
        "ffmpeg_installed": bool(shutil.which("ffmpeg")),
        "yt_dlp_version": getattr(yt_dlp.version, "__version__", "unknown"),
        "attempts": [],
    }
    for clients, use_cookies in [(["web_safari", "tv_embedded"], True), (None, True), (["android_vr", "ios"], False)]:
        try:
            res = ytdlp_extract(q, q, clients=clients, use_cookies=use_cookies)
            report["attempts"].append({"clients": clients, "cookies": use_cookies, "count": len(res), "titles": [t["title"] for t in res]})
        except Exception as exc:
            report["attempts"].append({"clients": clients, "cookies": use_cookies, "error": str(exc)})
    return jsonify(report)


@app.route("/api/resolve", methods=["GET"])
def resolve():
    q = (request.args.get("q") or "").strip()
    platform = (request.args.get("platform") or "all").strip().lower()
    try:
        offset = max(0, int(request.args.get("offset", "0")))
    except ValueError:
        offset = 0
    try:
        limit = min(30, max(1, int(request.args.get("limit", "12"))))
    except ValueError:
        limit = 12
    if not q:
        return jsonify({"status": "error", "error": "Missing query parameter 'q'"}), 400

    try:
        is_url, tracks = extract_tracks(q, platform=platform, limit=limit, offset=offset, public_base=get_public_base())
        if not tracks and offset == 0:
            return jsonify({"status": "error", "error": "No playable audio stream found for this link/query"}), 404
        return jsonify({
            "status": "ok",
            "query_type": "url" if is_url else "search",
            "has_more": (not is_url) and len(tracks) >= limit,
            "tracks": tracks,
        })
    except Exception as exc:
        logging.exception("Resolve failed")
        return jsonify({"status": "error", "error": str(exc)}), 500


@app.route("/api/related", methods=["GET"])
def related():
    q = (request.args.get("q") or "").strip()
    exclude_id = (request.args.get("exclude_id") or "").strip()
    exclude_ids_raw = (request.args.get("exclude_ids") or "").strip()
    excluded = {x.strip() for x in exclude_ids_raw.split(",") if x.strip()}
    if exclude_id:
        excluded.add(exclude_id)
    if not q:
        return jsonify({"status": "error", "error": "Missing query parameter 'q'"}), 400

    public_base = get_public_base()
    tracks = []
    try:
        # 1. Try YouTube Radio Mix (RD<id>) up to 3 tracks
        if re.fullmatch(r"[A-Za-z0-9_-]{11}", exclude_id):
            try:
                mix_url = f"https://www.youtube.com/watch?v={exclude_id}&list=RD{exclude_id}"
                ydl_mix = {
                    "quiet": True,
                    "no_warnings": True,
                    "extract_flat": "in_playlist",
                    "playlistend": 25,
                    "nocheckcertificate": True,
                }
                cookie_file = get_cookiefile()
                if cookie_file:
                    ydl_mix["cookiefile"] = cookie_file
                with yt_dlp.YoutubeDL(ydl_mix) as ydl:
                    info = ydl.extract_info(mix_url, download=False)
                    for entry in (info.get("entries") or []):
                        vid = entry.get("id")
                        if vid and vid not in excluded:
                            _, resolved = extract_tracks(f"https://www.youtube.com/watch?v={vid}", platform="youtube", limit=1, public_base=public_base)
                            if resolved:
                                tracks.extend(resolved)
                                excluded.add(vid)
                                if len(tracks) >= 3:
                                    break
            except Exception as mix_exc:
                logging.warning("YouTube Mix fallback failed: %s", mix_exc)

        # 2. Fallback to smart search (YouTube / SoundCloud) returning up to 4 tracks
        if not tracks:
            clean_q = clean_search_title(q) or q
            _, found = extract_tracks(clean_q, platform="all", limit=6, public_base=public_base)
            tracks = [t for t in found if t["id"] not in excluded][:4] or found[:4]

        return jsonify({"status": "ok", "tracks": tracks})
    except Exception as exc:
        logging.exception("Related failed")
        return jsonify({"status": "error", "error": str(exc)}), 500


def remux_to_m4a_file(raw_url: str, video_id: str) -> str:
    out_path = os.path.join(tempfile.gettempdir(), f"omniaudio_{video_id}.m4a")
    if os.path.exists(out_path) and os.path.getsize(out_path) > 20000:
        return out_path
    ua = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X)"
    # Try fast stream-copy first (near-instant for m4a/m3u8 AAC); fall back to AAC encode for webm/opus
    copy_cmd = [
        "ffmpeg", "-y", "-user_agent", ua, "-i", raw_url,
        "-vn", "-c:a", "copy", "-movflags", "+faststart", out_path,
    ]
    try:
        subprocess.run(copy_cmd, check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=90)
        if os.path.exists(out_path) and os.path.getsize(out_path) > 20000:
            return out_path
    except Exception:
        pass
    encode_cmd = [
        "ffmpeg", "-y", "-user_agent", ua, "-i", raw_url,
        "-vn", "-c:a", "aac", "-b:a", "192k", "-movflags", "+faststart", out_path,
    ]
    subprocess.run(encode_cmd, check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, timeout=120)
    return out_path


@app.route("/api/stream/<video_id>", methods=["GET"])
def stream_by_id(video_id):
    if not re.fullmatch(r"[A-Za-z0-9_-]{6,20}", video_id or ""):
        return jsonify({"error": "Invalid video ID"}), 400
    as_download = request.args.get("download") == "1"
    raw_url = resolve_raw_youtube_stream(video_id)
    if not raw_url:
        return jsonify({"error": "Could not resolve audio stream"}), 404

    if as_download:
        if shutil.which("ffmpeg"):
            try:
                m4a_path = remux_to_m4a_file(raw_url, video_id)
                return send_file(m4a_path, mimetype="audio/mp4", as_attachment=True, download_name=f"{video_id}.m4a")
            except Exception as exc:
                logging.warning("ffmpeg remux failed for %s: %s", video_id, exc)

    resp = stream_proxied_url(raw_url, as_download=as_download)
    if resp is None:
        STREAM_URL_CACHE.pop(video_id, None)
        raw_url = resolve_raw_youtube_stream(video_id)
        if not raw_url:
            return jsonify({"error": "Stream expired and could not refresh"}), 502
        resp = stream_proxied_url(raw_url, as_download=as_download)
        if resp is None:
            return jsonify({"error": "Upstream returned 403/410"}), 502
    return resp


@app.route("/api/proxy", methods=["GET"])
def proxy_stream():
    target_url = request.args.get("url", "")
    if not URL_REGEX.match(target_url):
        return jsonify({"error": "Invalid URL"}), 400
    resp = stream_proxied_url(target_url)
    if resp is None:
        return jsonify({"error": "Upstream returned 403/410"}), 502
    return resp


def run_telegram_bot():
    token = os.getenv("TELEGRAM_BOT_TOKEN", "").strip()
    if not token:
        return
    try:
        import asyncio
        from telegram import Update, InlineKeyboardButton, InlineKeyboardMarkup, BotCommand
        from telegram.ext import (
            ApplicationBuilder,
            CommandHandler,
            MessageHandler,
            CallbackQueryHandler,
            ContextTypes,
            filters,
        )

        async def post_init(application):
            await application.bot.set_my_commands([
                BotCommand("start", "ចាប់ផ្តើមប្រើប្រាស់ Bot"),
                BotCommand("play", "ស្វែងរក ឬចាក់ Audio ពីលីង"),
                BotCommand("search", "ស្វែងរកបញ្ជីបទចម្រៀង"),
                BotCommand("sc", "ស្វែងរកលើ SoundCloud"),
                BotCommand("status", "ពិនិត្យស្ថានភាព Server"),
                BotCommand("help", "បង្ហាញបញ្ជី Command"),
            ])

        async def start_cmd(update: Update, context: ContextTypes.DEFAULT_TYPE):
            await update.message.reply_text(
                "សួស្តី! 🎵 ខ្ញុំជា **OmniAudio Bot**\\n"
                "ផ្ញើចំណងជើងបទ ឬ Paste លីងពី YouTube, TikTok, Facebook, SoundCloud, Instagram មក ឬប្រើ /help ដើម្បីមើល Command។",
                parse_mode="Markdown",
            )

        async def help_cmd(update: Update, context: ContextTypes.DEFAULT_TYPE):
            await update.message.reply_text(
                "🤖 *OmniAudio Bot Commands*\\n\\n"
                "• `/play <ចំណងជើង ឬ លីង>` — ទាញយក Audio ភ្លាមៗ\\n"
                "• `/search <ចំណងជើង>` — ស្វែងរក 5 បទដើម្បីជ្រើសរើស\\n"
                "• `/sc <ចំណងជើង>` — ស្វែងរកលើ SoundCloud\\n"
                "• `/status` — ពិនិត្យស្ថានភាព Server\\n"
                "• ឬផ្ញើចំណងជើង / លីងដោយផ្ទាល់!",
                parse_mode="Markdown",
            )

        async def status_cmd(update: Update, context: ContextTypes.DEFAULT_TYPE):
            await update.message.reply_text("🟢 OmniAudio Backend កំពុងដំណើរការធម្មតា (Deno + EJS + pytubefix + Proxy Range)!")

        async def send_single_track(msg, query: str, platform: str = "all"):
            _, tracks = extract_tracks(query, platform=platform, limit=1)
            if not tracks:
                await msg.edit_text("❌ រកមិនឃើញ Audio ទេ។")
                return
            t = tracks[0]
            await msg.edit_text(
                f"🎵 *{t['title']}*\\n👤 {t['artist']}\\n🌐 Platform: {t['platform']}\\n🔗 [ស្តាប់ / ទាញយក Audio]({t['streamURL']})",
                parse_mode="Markdown",
            )

        async def play_cmd(update: Update, context: ContextTypes.DEFAULT_TYPE):
            query = " ".join(context.args).strip()
            if not query:
                await update.message.reply_text("⚠️ ឧទាហរណ៍៖ `/play VannDa Time To Rise`", parse_mode="Markdown")
                return
            msg = await update.message.reply_text("⏳ កំពុងទាញយក Audio...")
            try:
                await send_single_track(msg, query)
            except Exception as e:
                await msg.edit_text(f"⚠️ Error: {e}")

        async def sc_cmd(update: Update, context: ContextTypes.DEFAULT_TYPE):
            query = " ".join(context.args).strip()
            if not query:
                await update.message.reply_text("⚠️ ឧទាហរណ៍៖ `/sc lofi beats`", parse_mode="Markdown")
                return
            msg = await update.message.reply_text("⏳ កំពុងស្វែងរកលើ SoundCloud...")
            try:
                await send_single_track(msg, query, platform="soundcloud")
            except Exception as e:
                await msg.edit_text(f"⚠️ Error: {e}")

        async def search_cmd(update: Update, context: ContextTypes.DEFAULT_TYPE):
            query = " ".join(context.args).strip()
            if not query:
                await update.message.reply_text("⚠️ ឧទាហរណ៍៖ `/search Khmer Remix`", parse_mode="Markdown")
                return
            msg = await update.message.reply_text(f"🔎 កំពុងស្វែងរក `{query}`...", parse_mode="Markdown")
            try:
                _, tracks = extract_tracks(query, limit=5)
                if not tracks:
                    await msg.edit_text("❌ រកមិនឃើញលទ្ធផលទេ។")
                    return
                buttons = [
                    [InlineKeyboardButton(f"🎵 {t['title'][:40]}", callback_data=f"pick:{t['id']}")]
                    for t in tracks
                ]
                await msg.edit_text(
                    f"🎶 លទ្ធផលសម្រាប់ *{query}* (ជ្រើសរើស 1 បទ)៖",
                    reply_markup=InlineKeyboardMarkup(buttons),
                    parse_mode="Markdown",
                )
            except Exception as e:
                await msg.edit_text(f"⚠️ Error: {e}")

        async def on_pick(update: Update, context: ContextTypes.DEFAULT_TYPE):
            query = update.callback_query
            await query.answer()
            track_id = (query.data or "").replace("pick:", "", 1)
            t = TRACK_CACHE.get(track_id)
            if not t:
                await query.edit_message_text("⚠️ ទិន្នន័យផុតកំណត់ សូមស្វែងរកម្តងទៀត។")
                return
            await query.edit_message_text(
                f"🎵 *{t['title']}*\\n👤 {t['artist']}\\n🌐 Platform: {t['platform']}\\n🔗 [ស្តាប់ / ទាញយក Audio]({t['streamURL']})",
                parse_mode="Markdown",
            )

        async def handle_text(update: Update, context: ContextTypes.DEFAULT_TYPE):
            query = (update.message.text or "").strip()
            if not query:
                return
            msg = await update.message.reply_text("⏳ កំពុងស្វែងរក និងទាញយក Audio...")
            try:
                await send_single_track(msg, query)
            except Exception as e:
                await msg.edit_text(f"⚠️ Error: {e}")

        loop = asyncio.new_event_loop()
        asyncio.set_event_loop(loop)
        tg_app = ApplicationBuilder().token(token).post_init(post_init).build()
        tg_app.add_handler(CommandHandler("start", start_cmd))
        tg_app.add_handler(CommandHandler("help", help_cmd))
        tg_app.add_handler(CommandHandler("status", status_cmd))
        tg_app.add_handler(CommandHandler("play", play_cmd))
        tg_app.add_handler(CommandHandler("sc", sc_cmd))
        tg_app.add_handler(CommandHandler("search", search_cmd))
        tg_app.add_handler(CallbackQueryHandler(on_pick, pattern="^pick:"))
        tg_app.add_handler(MessageHandler(filters.TEXT & ~filters.COMMAND, handle_text))
        tg_app.run_polling(stop_signals=None)
    except Exception as exc:
        logging.error("Telegram bot failed to start: %s", exc)


if __name__ == "__main__":
    if os.getenv("TELEGRAM_BOT_TOKEN"):
        threading.Thread(target=run_telegram_bot, daemon=True).start()
    port = int(os.environ.get("PORT", 10000))
    app.run(host="0.0.0.0", port=port)
