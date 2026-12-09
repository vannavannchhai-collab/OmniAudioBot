# OmniAudio Bot (iOS SwiftUI + GitHub Actions IPA + Multi-Platform Audio Backend)

## 1. មុខងារសំខាន់ៗ (Features)
- **Smart Bot Input**: គ្រាន់តែសរសេរចំណងជើងបទ ឬ Paste លីងពី YouTube, TikTok, Facebook, SoundCloud, Instagram ដើម្បីចាក់ Audio ភ្លាមៗ។
- **Cool Dark UX/UI**: រចនាបថ Neon Glassmorphism ស្របគ្រប់អេក្រង់ទូរស័ព្ទ iPhone (ចាប់ពី iPhone SE / mini ដល់ Pro Max)។
- **Background & Lock Screen Audio**: ចាក់បន្តពេលបិទអេក្រង់ + បញ្ជា Play/Pause/Next/Seek លើ Lock Screen។
- **GitHub Actions Auto-Build IPA**: Build ឯកសារ `.ipa` (Unsigned) ដោយស្វ័យប្រវត្តិសម្រាប់ Sideload តាម ESign។

## 2. របៀប Build `.ipa` លើ GitHub Actions
1. បង្កើត Repo ថ្មីលើ GitHub (ឧ. `OmniAudioBot`)។
2. បើក `push_to_github.py` ក្នុង a-Shell លើ iPhone ដើម្បី Push កូដទាំងអស់ទៅ GitHub។
3. ចូលទៅ Tab **Actions** លើ GitHub -> រង់ចាំ workflow `Build Unsigned iOS IPA` រត់ចប់ -> ទាញយក `OmniAudio-unsigned-ipa`។
4. យកទៅ Sign & Install តាម ESign លើ iPhone។

## 3. របៀបដាក់ Backend លើ Render (Free Tier)
1. Deploy ថត `backend/` លើ Render.com ដោយប្រើ Docker។
2. (ស្រេចចិត្ត) បន្ថែម Environment Variable `TELEGRAM_BOT_TOKEN` ដើម្បីបើក Telegram Bot ដំណើរការព្រមគ្នា។
3. Copy URL ពី Render ទៅដាក់ក្នុង **Settings** នៃ App OmniAudio Bot។
