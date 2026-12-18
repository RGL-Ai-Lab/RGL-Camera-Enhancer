![RGL Camera Enhancer](docs/banner.svg)

# RGL Camera Enhancer
**A native, GPU-powered camera preview for Apple Silicon.**

[Polski](README.pl.md) · [MIT License](LICENSE) · [Download ARM64 ZIP](downloads/RGL-Camera-Enhancer-0.1.0-arm64.zip) · [SHA-256](downloads/SHA256SUMS.txt)

Adjust the look of your built-in camera in a private local preview. AVFoundation captures frames; Core Image applies filters; Metal renders the result. Camera modes are detected dynamically and actual frame dimensions and frame rate are displayed during capture.

![Illustrated camera preview and controls](docs/preview.svg)

*Illustrative interface diagram; not a screenshot or real camera capture.*

## Features
- Six controls: sharpness, noise reduction, contrast, gamma, color temperature and saturation.
- Natural, Enhanced, Low light and Unfiltered presets.
- Built-in camera mode detection for formats supporting 30 FPS.
- Explicit Start/Stop; no microphone, recording, networking or background capture.

## Install

1. Download the ZIP above, extract it, and move the application to Applications or ~/Applications.
2. Open it from Finder. The build is ad-hoc signed, not Apple-notarized. Use standard macOS approval in Privacy & Security only if you trust the source; never disable Gatekeeper or SIP.
3. Click Start and grant camera access when requested. Select a supported mode and adjust controls.

Apple Silicon with Metal, built-in camera and macOS 14+ is the intended target. This early build has only been compiled and GPU-smoke-tested on an M4 with macOS 27.2.1; physical camera capture and layout are not yet independently qualified.

## Build from source

    git clone https://github.com/RGL-Ai-Lab/RGL-Camera-Enhancer.git
    cd RGL-Camera-Enhancer
    ./build.sh

Requires Xcode or Command Line Tools. The build produces a signed ARM64 ZIP in downloads and runs the synthetic GPU test. Remove the app in Finder to uninstall; the app creates no login item.

## Scope

Version 0.1.0 is a **preview-only alpha**. It is not a virtual camera, does not output to OBS, and does not implement Center Stage controls or lens calibration. A filter may not improve all images. The program does not save or transmit frames. Camera access is optional and requested only after Start.

[Validation](docs/VALIDATION.md) · [RGL Open Source](https://github.com/RGL-Ai-Lab) · [YouTube](https://www.youtube.com/channel/UCF1jxJh6JCfRQazdSQlh79g) · [Patronite](https://patronite.pl/retrogaminglab)
