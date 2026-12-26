# SiteMirror Pro 3.1 for macOS

একটি অনুমতিপ্রাপ্ত ওয়েবসাইটের অফলাইন কপি রাখার জন্য Swift, AppKit ও WebKit দিয়ে তৈরি Mac প্রজেক্ট।

## প্রথমবার চালানো

১. ZIP পুরোটা খুলুন। ভেতরের তিনটি আইটেম একসঙ্গে রাখুন। প্যাকেজের SiteMirror.app-এ সোর্স আছে। প্রথমে ইনস্টলার চালাতে হবে।

২. macOS Sonoma 14 বা পরের সংস্করণে Terminal খুলুন। `cd ` লিখে শেষে একটি স্পেস দিয়ে আনজিপ করা ফোল্ডার Terminal-এ টেনে এনে Return চাপুন। তারপর চালান

```bash
bash Install.command
```

৩. Swift compiler না থাকলে `xcode-select --install` চালিয়ে Apple Command Line Tools ইনস্টল করুন। ইনস্টল শেষ হলে আগের কমান্ড আবার চালান। অ্যাপ চালাতে Python, Node.js, Homebrew বা আলাদা প্যাকেজ লাগে না।

৪. ইনস্টলার স্থানীয়ভাবে অ্যাপ বানিয়ে স্বাক্ষর যাচাই করে `~/Applications/SiteMirror.app`-এ রাখে। Finder-এ ⇧⌘G চাপলে ওই পথ খোলা যায়। একই জায়গায় পুরোনো SiteMirror থাকলে সেটি ব্যাকআপ করে। আগের সংস্করণ যদি /Applications-এ থাকে, সেটি আলাদা থাকবে।

## ওয়েবসাইট কপি

- HTTPS ঠিকানা দিয়ে Go চাপুন। প্রয়োজন হলে সাইটের নিজস্ব ফর্মে লগইন করুন। লগইন শেষ হলে যে পেজটি রাখতে চান সেটি খুলুন। পেজের লেখা ও ছবি আসা পর্যন্ত অপেক্ষা করুন।
- প্রথম পরীক্ষায় Pages 1, Depth 0 ও Delay 500 ms দিন। এতে মূল পেজ ও তার প্রয়োজনীয় ফাইল ডাউনলোড হবে। পরের পরীক্ষায় Pages 10 এবং Depth 2 দিতে পারেন।
- অতিরিক্ত ছবি বা ফন্টের জন্য নির্দিষ্ট হোস্ট দরকার হলে Extra asset hosts ঘরে কমা দিয়ে শুধু নাম লিখুন। যেমন `cdn.example.org, fonts.example.org`। ওই হোস্টে সাইটের লগইন কুকি পাঠানো হয় না।
- Archive folder থেকে ব্যক্তিগত ফোল্ডার বাছুন। Start / Resume চাপুন। Show files থেকে index.html খুলুন। ARCHIVE-REPORT.txt-তে ব্যর্থ ফাইলের তালিকা আছে।
- Pause দিলে চলমান ফাইল শেষ হওয়ার পর অপেক্ষা করবে। Stop চলমান কাজ বাতিল করে। আবার একই অ্যাকাউন্ট, শুরুর ঠিকানা, ফোল্ডার, Pages, Depth ও অতিরিক্ত হোস্ট ব্যবহার করে Start / Resume দিন। শেষ না হওয়া ফাইল শুরু থেকে আনা হবে।
- New archive বেছে নিলে আগের কপির নাম বদলে নতুন কপি শুরু হবে। ৩.০-এর অসমাপ্ত কাজ ৩.১-এ সরাসরি চালানো যায় না।
- Clear session ব্রাউজারের চলতি সেশন সরায়। ডিস্কে রাখা ব্যক্তিগত কপি থেকে যায়। ব্যক্তিগত পেজ ও গোপন URL থাকতে পারে বলে অন্য কাউকে আর্কাইভ বা লুকানো ম্যানিফেস্ট পাঠাবেন না।

## Build and project

This is a source release. It targets macOS 14.0 on the Mac running the build, using its active Apple Silicon or Intel architecture. For a build and ad hoc signature check without installing, run `bash Install.command --check`. This is a local build, without Developer ID distribution signing or notarization.

In Finder choose **Show Package Contents** on the extracted SiteMirror.app. Open **Contents → Resources → SiteMirror.xcodeproj** to edit in Xcode. The project is optional. The command installer compiles the same Swift files and copies the icon and WebKit converter. The original source stays in the extracted package.

| Resource | Purpose |
|---|---|
| SiteMirror.swift | AppKit window, menu, session, login browser and controls |
| MirrorEngine.swift | URLSession transfers, queue, scope, file checks and recovery |
| Archive.js | DOM and stylesheet conversion inside WebKit |
| AppIcon.icns | Ten icon representations from 16 to 1024 physical pixels |
| Checks.html | Open in a browser from the extracted Resources folder to repeat ten local conversion checks |

## Limits and privacy

Use only on content you are allowed to archive. Check the site's terms and robots rules yourself. This version does not parse robots.txt. It uses one queued request at a time and a configurable delay. Some sites use links for actions. Use Depth 0 on account or administrative pages. Common destructive and logout links are excluded, but the app cannot identify every side effect.

The first page uses the rendered browser DOM. Other pages use UTF-8 HTML responses and an ephemeral cookie session. A separate WebKit view converts the documents. Pages are scoped to the starting scheme, host and port. Live browser navigation can load third-party content. Extra archive asset hosts use HTTPS on port 443 without cookies. Plain HTTP is limited to loopback testing. Some identity providers disallow embedded login or need pop-ups. Browser-only tokens and sessions that expire may require manual sign-in again.

Offline pages are static. Scripts, frames, form submission and ordinary form values are removed. External script files may be saved as inactive resources. Server actions, interaction-driven content, streaming, SPA routes, and some unusual CSS or image formats may be incomplete. Unarchived navigation links can still open online if clicked. Limits are 5,000 pages, 20,000 total items, 12 MiB per HTML/CSS file and 96 MiB per other file, checked after transfer. Keep enough disk space. Only resume your own untouched archive. Saved content and the URL checkpoint are unencrypted.

## Verification scope

The project was checked on Linux. Two Swift syntax trees, the Xcode project references, plist, icon chunks, installer shell syntax, simulated installer paths and ZIP layout were checked. The local converter tests and an offline multi-page fixture were exercised in headless WebKit and Chromium, including relative links, query variants, cyclic CSS imports, images, form cleanup, queue deduplication and navigation in both directions. The installer simulation used substitutes for Apple tools.

Native Swift type checking against the macOS SDK, application launch, Finder and Dock appearance, actual signing, real sign-in, and stop/restart of native network transfers require a Mac. No particular later macOS version is certified. The --check option compiles and verifies the local bundle without replacing any installed app.
