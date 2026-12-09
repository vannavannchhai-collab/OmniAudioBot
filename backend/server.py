import os
import re
import tempfile
import threading
import logging
from urllib.parse import urlparse, parse_qs, quote_plus
from flask import Flask, request, jsonify, Response
import yt_dlp
import requests

logging.basicConfig(level=logging.INFO)
app = Flask(__name__)

URL_REGEX = re.compile(r"^https?://", re.IGNORECASE)
TRACK_CACHE = {}

PIPED_INSTANCES = [
    "https://pipedapi.kavin.rocks",
    "https://pipedapi.tokhmi.xyz",
    "https://pipedapi.moomoo.me",
    "https://api.piped.yt",
]

INVIDIOUS_INSTANCES = [
    "https://inv.nadeko.net",
    "https://invidious.nerdvpn.de",
    "https://yt.artemislena.eu",
    "https://invidious.privacyredirect.com",
]


def get_cookiefile():
    raw_cookies = os.getenv("YOUTUBE_COOKIES", "").strip()
    if not raw_cookies:
        return None
    cookie_path = os.path.join(tempfile.gettempdir(), "yt_cookies.txt")
    with open(cookie_path, "w", encoding="utf-8") as f:
        f.write(raw_cookies)
    return cookie_path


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


def innertube_fetch_video(video_id: str):
    """Direct YouTube InnerTube IOS client fallback."""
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
        r = requests.post(endpoint, json=payload, headers=headers, timeout=12)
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
            r = requests.get(f"{base}/streams/{video_id}", timeout=8)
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
            r = requests.get(f"{base}/api/v1/videos/{video_id}", timeout=8)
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


def piped_search(query: str, limit: int = 6):
    for base in PIPED_INSTANCES:
        try:
            r = requests.get(f"{base}/search?q={quote_plus(query)}&filter=music_songs", timeout=8)
            if r.status_code != 200:
                r = requests.get(f"{base}/search?q={quote_plus(query)}&filter=videos", timeout=8)
            if r.status_code != 200:
                continue
            items = (r.json() or {}).get("items") or []
            tracks = []
            for item in items[:limit]:
                url_part = item.get("url") or ""
                vid = url_part.split("v=")[-1].split("&")[0] if "v=" in url_part else ""
                if not vid:
                    continue
                resolved = piped_fetch_video(vid) or innertube_fetch_video(vid)
                if resolved:
                    tracks.extend(resolved)
                if len(tracks) >= limit:
                    break
            if tracks:
                return tracks
        except Exception as exc:
            logging.warning("Piped search %s failed: %s", base, exc)
    return []


def extract_tracks(query: str, platform: str = "all", limit: int = 8):
    is_url = bool(URL_REGEX.match(query.strip()))
    ydl_opts = {
        "format": "bestaudio[ext=m4a]/bestaudio/best",
        "quiet": True,
        "no_warnings": True,
        "skip_download": True,
        "extract_flat": False,
        "noplaylist": True,
        "nocheckcertificate": True,
        "geo_bypass": True,
        "extractor_args": {
            "youtube": {
                "player_client": ["android", "ios", "tv_embedded", "web_embedded"],
            }
        },
    }
    cookie_file = get_cookiefile()
    if cookie_file:
        ydl_opts["cookiefile"] = cookie_file

    target = query.strip()
    if not is_url:
        if platform == "soundcloud":
            target = f"scsearch{limit}:{target}"
        else:
            target = f"ytsearch{limit}:{target}"

    tracks = []
    yt_err = None
    try:
        with yt_dlp.YoutubeDL(ydl_opts) as ydl:
            info = ydl.extract_info(target, download=False)
            entries = info.get("entries") if isinstance(info, dict) and "entries" in info else [info]

            for entry in entries:
                if not entry:
                    continue
                stream_url = entry.get("url")
                if not stream_url and entry.get("formats"):
                    audio_formats = [
                        f for f in entry["formats"]
                        if f.get("acodec") != "none" and f.get("url")
                    ]
                    if audio_formats:
                        stream_url = audio_formats[-1]["url"]
                if not stream_url:
                    continue

                track_id = str(entry.get("id") or abs(hash(stream_url)))
                track = {
                    "id": track_id,
                    "title": entry.get("title") or "Unknown Audio",
                    "artist": entry.get("uploader") or entry.get("channel") or "Unknown Artist",
                    "platform": detect_platform(entry.get("extractor") or entry.get("webpage_url") or query),
                    "duration": float(entry.get("duration") or 0),
                    "thumbnailURL": entry.get("thumbnail"),
                    "streamURL": stream_url,
                    "webpageURL": entry.get("webpage_url") or query,
                }
                TRACK_CACHE[track_id] = track
                tracks.append(track)
    except Exception as exc:
        yt_err = exc
        logging.warning("yt-dlp failed (%s), trying fallbacks...", exc)

    if not tracks:
        if is_url:
            vid = extract_youtube_id(query)
            if vid:
                tracks = innertube_fetch_video(vid) or piped_fetch_video(vid) or invidious_fetch_video(vid)
        else:
            tracks = piped_search(query, limit=min(limit, 5))

    if not tracks and yt_err:
        raise yt_err

    return is_url, tracks


@app.route("/", methods=["GET"])
def health():
    return jsonify({"status": "ok", "service": "OmniAudio Bot Backend"})


@app.route("/api/resolve", methods=["GET"])
def resolve():
    q = (request.args.get("q") or "").strip()
    platform = (request.args.get("platform") or "all").strip().lower()
    if not q:
        return jsonify({"status": "error", "error": "Missing query parameter 'q'"}), 400

    try:
        is_url, tracks = extract_tracks(q, platform=platform)
        return jsonify({
            "status": "ok",
            "query_type": "url" if is_url else "search",
            "tracks": tracks,
        })
    except Exception as exc:
        logging.exception("Resolve failed")
        return jsonify({"status": "error", "error": str(exc)}), 500


@app.route("/api/related", methods=["GET"])
def related():
    q = (request.args.get("q") or "").strip()
    exclude_id = (request.args.get("exclude_id") or "").strip()
    if not q:
        return jsonify({"status": "error", "error": "Missing query parameter 'q'"}), 400
    try:
        _, tracks = extract_tracks(f"{q} audio", platform="all", limit=5)
        filtered = [t for t in tracks if t["id"] != exclude_id]
        return jsonify({"status": "ok", "tracks": filtered or tracks})
    except Exception as exc:
        logging.exception("Related failed")
        return jsonify({"status": "error", "error": str(exc)}), 500


@app.route("/api/proxy", methods=["GET"])
def proxy_stream():
    target_url = request.args.get("url", "")
    if not URL_REGEX.match(target_url):
        return jsonify({"error": "Invalid URL"}), 400
    r = requests.get(target_url, stream=True, timeout=20)
    return Response(
        r.iter_content(chunk_size=16384),
        content_type=r.headers.get("Content-Type", "audio/mpeg"),
    )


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
            await update.message.reply_text("🟢 OmniAudio Backend កំពុងដំណើរការធម្មតា (yt-dlp + InnerTube + Piped/Invidious ready)!")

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
