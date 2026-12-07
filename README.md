<div align="center">
  <img src="assets/logo_101.jpg" width="130" alt="101 HUB IDE Logo">
  <h1>101 HUB IDE</h1>
  <p><strong>Enterprise Android Integrated Development Environment, Autonomous AI Operations &amp; Cybersecurity Platform</strong></p>

  <img src="https://img.shields.io/badge/Platform-Android_7.0--15%2B-white?style=flat-square&logo=android&logoColor=black&labelColor=black">
  <img src="https://img.shields.io/badge/Execution-Root_%26_Non--Root-white?style=flat-square&labelColor=black">
  <img src="https://img.shields.io/badge/Modules-16_Workbenches-white?style=flat-square&labelColor=black">
  <img src="https://img.shields.io/badge/Autonomous_Tools-33-white?style=flat-square&labelColor=black">
  <img src="https://img.shields.io/badge/Languages-22%2B-white?style=flat-square&labelColor=black">
  <img src="https://img.shields.io/badge/Developer-Black_Demon-white?style=flat-square&labelColor=black">
  <img src="https://img.shields.io/badge/Organization-101_HUB-white?style=flat-square&labelColor=black">
  <br><br>
  <a href="https://github.com/blackdemon101/101-hub-ide/releases/latest">
    <img src="https://img.shields.io/badge/Download_APK-v3.0.0_Release-white?style=for-the-badge&logo=android&logoColor=black&labelColor=black" alt="Download Latest APK">
  </a>
</div>

---

## Executive Overview

**101 HUB IDE** is an enterprise-grade, bilingual (Arabic RTL / English LTR) mobile software engineering, Linux containerization, Android systems analysis, and authorized cybersecurity platform engineered by **Black Demon** under **101 HUB**.

Designed in a strict monochrome obsidian-black and minimal-white corporate interface, **101 HUB IDE** operates natively across **both Rooted and Non-Rooted Android devices**—bridging sandboxed Android execution, automated PRoot Linux containers, Termux environments, Shizuku (`rish`), privileged `su` shells, and full Linux `chroot` instances within a single unified architecture.

---

## Platform Architecture

```mermaid
flowchart TB
    UI["101 HUB IDE Monochrome Interface (16 Workbenches + Command Palette)"]
    AI["Autonomous AI Orchestrator (13+ API Providers / 33 Execution Tools)"]
    CYBER["Cybersecurity & Intelligence Engine (Network / Web / OSINT / Crypto / Forensics)"]
    NATIVE["Native Android MethodChannel Bridge (MainActivity.kt)"]
    NONROOT["Non-Root Execution: Sandbox / PRoot Linux / Termux / Shizuku"]
    ROOT["Root Execution: su Shell / Linux Chroot / Kernel & Netfilter"]

    UI --> AI
    UI --> CYBER
    UI --> NATIVE
    AI --> CYBER
    AI --> NATIVE
    NATIVE --> NONROOT
    NATIVE --> ROOT
```

---

## Comprehensive Module Matrix (16 Workbenches)

| Module | Enterprise Capabilities |
| :--- | :--- |
| **Command Hub** | Live hardware & OS telemetry (Root/Magisk/KernelSU/APatch, ABI, RAM, Storage, Battery, Wi-Fi), instant AI mission launcher, global module filter, and quick Command Palette |
| **Autonomous Agent** | 33 real executable tools, multi-step self-correcting loop (up to 25 steps), live inspectable tool logs, stop/abort control, persistent history, and autonomous Linux/package provisioning |
| **Code Editor** | Multi-file tabbed editor with real-time syntax highlighting, Go-to-Line/Find-Replace, symbol accessory bar, JSON formatter, file duplication/rename, CLI run arguments, and 22+ language runner |
| **Universal Shell** | Multi-session (`TTY #1..N`) terminal supporting 6 execution modes, command history, interactive `stdin` streaming for background daemons, and session export |
| **Cybersecurity Suite** | 7-workbench enterprise security platform covering LAN discovery, `/proc/net` decoding, port/banner auditing, HTTP/SSL audits, DNS/RDAP/OSINT, cryptography, binary forensics, OWASP baselines, and tool arsenal |
| **Android Internals** | Installed app & permission enumerator (`PackageManager`), static APK analyzer (exported components, `debuggable`/`allowBackup`, DEX, native `.so`), live `Logcat` viewer, and `getprop`/mount inspector |
| **API & WebSocket Studio** | Full HTTP/REST/GraphQL request builder (`GET`/`POST`/`PUT`/`PATCH`/`DELETE`/`HEAD`/`OPTIONS`), JSON formatting, `cURL` export, and live `ws://`/`wss://` WebSocket client |
| **Data & SQL Studio** | SQLite query runner (native `sqlite3` or Python `sqlite3` fallback), JSON prettify/minify, JSON-to-CSV, JSON-to-Dart model generator, and live RegEx tester |
| **Version Control (Git)** | Repository initialization, `clone`, `status`, `diff`, `log`, `add & commit`, branch management, `.gitignore` provisioning, `pull`/`push`, and AI commit analysis |
| **DevOps & Infrastructure** | Remote `ssh`/`scp` orchestrator, Ed25519 key generator, and production generators for `Dockerfile`, `docker-compose.yml`, Kubernetes YAML, Nginx proxy, and `systemd` units |
| **Engineering Utilities** | IPv4 CIDR & subnet calculator, TCP RTT latency benchmark, integer radix & byte unit converter, Unix epoch decoder, batch UUID v4 generator, and line-by-line text diff |
| **Environments & Packages** | One-click Alpine 3.20 / Ubuntu 24.04 RootFS + PRoot bootstrapper, 34-toolchain readiness probe, curated packs, unified installer (`apk`/`apt`/`pkg`/`pip`/`npm`/`cargo`/`go`), and daemon manager |
| **Web Inspector** | Integrated `WebView` with localhost shortcuts (`:8080`, `:3000`, `:5000`), JavaScript REPL console, and raw HTTP source/headers/links extractor |
| **Model Providers** | Built-in presets for OpenAI, Google Gemini, Anthropic Claude, OpenRouter, DeepSeek, Groq, xAI Grok, Mistral, Together AI, Cerebras, Fireworks AI, Ollama, and LM Studio + governance policies |
| **Code Encyclopedia** | Searchable reference library of production templates across Python, Node.js, HTML5, C++, Rust, Go, SQL, Docker, and Linux shell diagnostics |
| **System Settings** | Corporate monochrome theme presets, bilingual Arabic/English switcher, custom agent policy instructions, workspace selector, and full ZIP archive backup |

---

## Autonomous AI Environment & 33 Tools

Unlike passive chat assistants, the **101 HUB IDE** agent has direct programmatic access to the device execution environment and adapts automatically between rooted and non-rooted smartphones:

* **Environment & Provisioning:** `get_device_environment`, `install_linux_env`, `install_packages`, `download_file`, `archive_ops`
* **Workspace & Code Operations:** `list_files`, `read_file`, `write_file`, `edit_file`, `delete_file`, `search_code`, `run_code_file`
* **Shell & Background Daemons:** `run_command`, `run_root_command`, `start_background_task`, `check_background_task`, `kill_background_task`
* **Network & Web Security:** `discover_lan`, `scan_ports`, `ping_latency`, `subnet_calc`, `dns_lookup`, `whois_rdap`, `ssl_audit`, `http_request`, `web_security_audit`, `dir_fuzz`, `subdomain_enum`, `full_recon`
* **Forensics, Cryptography & Android:** `crypto_lab`, `inspect_binary`, `scan_secrets`, `android_inspect`

---

## Universal Root & Non-Root Compatibility

| Mode | Privilege Level | Capabilities |
| :--- | :--- | :--- |
| **Sandbox Shell** | Standard Android App | Native `/system/bin/sh`, Toybox, pure-Dart networking, file tools, and local workspace operations |
| **PRoot Linux** | Non-Root Container | Full Alpine/Ubuntu userspace (`apk`/`apt`, Python, Node, GCC, Git, Nmap) without root access |
| **Termux Bridge** | Non-Root Userspace | Direct integration with `/data/data/com.termux/files/usr/bin` when installed |
| **Shizuku (`rish`)** | Elevated ADB Scope | Executes privileged Android `pm`/`am`/`dumpsys`/`logcat` commands without root |
| **Root Shell (`su`)** | Full Superuser | Supports Magisk, KernelSU, APatch, and SuperSU for `nmap -sS`, `tcpdump`, `iptables`, `ss`, system inspection |
| **Root Chroot** | Kernel Chroot | Bind-mounts `/dev`, `/proc`, `/sys`, and `/workspace` into full Linux RootFS with root privileges |

---

## Supported Languages & Formats

Python • JavaScript (Node.js) • TypeScript (`tsx` / `ts-node` / `bun` / `deno`) • C (`gcc` / `clang`) • C++ (`g++` / `clang++`) • Rust • Go • Java • Kotlin • Dart • PHP • Ruby • Perl • Lua • R • Shell / Bash • SQL (SQLite) • HTML5 / CSS (Live Preview) • JSON (Formatter & Validator) • Markdown (Live Render) • APK (Native Static Analyzer)

---

## Installation & Releases

Prebuilt signed release APKs (`101-HUB-IDE-v3.0.0-release.apk`) with verified `SHA-256` checksums are published directly in [GitHub Releases](https://github.com/blackdemon101/101-hub-ide/releases).

## Automated APK Build (CI/CD)

Every push to `main`, `master`, or version tag (`v*`) triggers the GitHub Actions pipeline defined in `.github/workflows/build.yml`, generating the release APK (`101-hub-ide-apk`):

1. Initializes Android platform scaffolding via `flutter create --platforms=android --org com.blackdemon --project-name hub_101_ide .`
2. Configures Android permissions (`INTERNET`, `ACCESS_WIFI_STATE`, `MANAGE_EXTERNAL_STORAGE`, `QUERY_ALL_PACKAGES`, `FOREGROUND_SERVICE`), SDK targets (`minSdk 24`, `targetSdk 35`, `compileSdk 36`), launcher icons from `assets/logo_101.jpg`, and `native_android/MainActivity.kt`.
3. Executes `flutter pub get` and `flutter build apk --release`.

---

## Responsible Use Notice

All network discovery, port auditing, web assessment, and binary analysis capabilities integrated into **101 HUB IDE** are engineered strictly for authorized security testing, educational research, system administration, and defensive auditing on infrastructure you own or have explicit written authorization to evaluate.

---

<div align="center">
  <p><strong>© 2026 101 HUB — Developed by Black Demon</strong></p>
</div>
