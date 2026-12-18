![RGL Camera Enhancer](docs/banner.svg)

# RGL Camera Enhancer

[English](README.md) · [Licencja MIT](LICENSE) · [Pobierz ZIP ARM64](downloads/RGL-Camera-Enhancer-0.1.0-arm64.zip) · [SHA-256](downloads/SHA256SUMS.txt)

Lokalny podgląd wbudowanej kamery Maca z regulacją ostrości, redukcji szumów, kontrastu, gammy, temperatury i nasycenia. AVFoundation, Core Image i Metal. Automatycznie wykrywa formaty kamery obsługujące 30 FPS.

![Schemat interfejsu](docs/preview.svg)

*Wizualizacja funkcji, nie rzeczywisty zrzut ekranu.*

Rozpakuj ZIP, przenieś aplikację do Applications lub ~/Applications i uruchom w Finderze. Kliknij Start oraz udziel dostępu do kamery. Aplikacja jest podpisana lokalnie, bez notaryzacji Apple. Nie wyłączaj zabezpieczeń macOS.

Wersja 0.1.0 alpha: wyłącznie lokalny podgląd, bez nagrywania, transmisji, mikrofonu i wirtualnej kamery OBS. Test syntetycznej klatki Metal/Core Image przeszedł na M4. Fizyczne przechwytywanie i układ interfejsu wymagają dalszych testów. Docelowo macOS 14+ na Apple Silicon; starszych systemów nie zweryfikowano.

Kompilacja (Xcode lub Command Line Tools):

    git clone https://github.com/RGL-Ai-Lab/RGL-Camera-Enhancer.git
    cd RGL-Camera-Enhancer
    ./build.sh

Aby odinstalować, usuń aplikację w Finderze. Brak autostartu i przesyłania danych.
