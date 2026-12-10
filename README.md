<p align="center">
  <img src="docs/logo.png" width="160" alt="Logo Sift">
</p>

<h1 align="center">Sift</h1>

<p align="center">
  Natywny optymalizator macOS „jednym kliknięciem” — SwiftUI, czarny motyw, bez telemetrii i bez połączeń z internetem.<br>
  macOS 14+ · Apple Silicon i Intel
</p>

> Dawniej **MacSweep**. Po instalacji Sift przenosi ustawienia i historię czyszczeń automatycznie. Pełny dostęp do dysku trzeba nadać ponownie (dla Sift), a starą aplikację możesz usunąć.

---

Kliknij **„Optymalizuj”** → Sift równolegle skanuje cache, logi, pliki tymczasowe, cache przeglądarek, Xcode, narzędzia deweloperskie, Kosz, stare pobrane pliki i nieużywane aplikacje → pokazuje podsumowanie z checkboxami → po kliknięciu **„Wyczyść X GB”** przenosi zaznaczone elementy do Kosza.

## Funkcje

| Sekcja | Co robi |
|---|---|
| **Pulpit** | Przycisk „Optymalizuj”, CPU, RAM (z presją pamięci), dysk, czas pracy, bateria, ostatnie czyszczenie — odświeżane co 2 s |
| **Smart Scan** | Skan → podsumowanie (rozwijane kategorie, odznaczanie pojedynczych elementów) → czyszczenie → ekran sukcesu. Kategorie obejmują też Android, Gradle i Docker |
| **Twój rok** | Roczne podsumowanie: zwolnione miejsce, najlepszy miesiąc, seria tygodni, kategorie; zapis jako obraz PNG |
| **Mapa dysku** | Wykres słonecznikowy zajętości (katalog domowy, cały dysk lub wybrany folder), wchodzenie w głąb kliknięciem |
| **Duplikaty** | Identyczne pliki (SHA-256), automatyczny wybór kopii do zostawienia; jedna kopia zawsze zostaje |
| **Projekty** | `node_modules`, `venv`, `build`, `.build`, `target`, `Pods` i inne w starych projektach |
| **Procesy** | Procesor, pamięć i wybudzenia (energia) Twoich procesów; zamykanie i wymuszanie zamknięcia |
| **Prywatność** | Historia i ciasteczka przeglądarek, ostatnie pliki; lista uprawnień aplikacji (kamera, mikrofon, nagrywanie ekranu…) z odbieraniem |
| **Aktualizacje** | Nowsze wersje aplikacji (Sparkle, Homebrew, GitHub) — tylko po włączeniu, bo łączy się z internetem |
| **Pasek menu** | Wolne miejsce, RAM, „Szybkie czyszczenie”, ostrzeżenie o małej ilości miejsca, czyszczenie według harmonogramu |
| **Czyszczenie** | Szczegółowa tabela kategorii z ostatniego skanu, sortowanie po rozmiarze/nazwie/dacie |
| **Deinstalator** | Aplikacje z `/Applications` i `~/Applications` + pozostałości w 10 lokalizacjach `~/Library` |
| **Elementy startowe** | LaunchAgents/LaunchDaemons; włączanie/wyłączanie agentów użytkownika; SMAppService |
| **Duże pliki** | Pliki > 100 MB w katalogu domowym, grupowane (wideo, archiwa, obrazy dysków, inne), Quick Look |
| **Konserwacja** | Cache DNS, `purge`, indeks Spotlight, baza Launch Services |
| **Ustawienia** | Progi, wykluczenia, tryb Kosz / trwałe usuwanie, historia czyszczeń z wykresem (tygodnie i miesiące) |

## Instalacja

Są trzy sposoby — wybierz jeden.

### Sposób 1: gotowa aplikacja (najprostszy)

1. Wejdź w [**Releases**](https://github.com/gaddlyfr/Sift/releases/latest) i pobierz plik `Sift-<wersja>.zip` (np. `Sift-1.0.1.zip`).
2. Kliknij dwukrotnie pobrany plik `.zip` — rozpakuje się `Sift.app`.
3. Przeciągnij `Sift.app` do folderu **Aplikacje** (`/Applications`).
4. Pierwsze uruchomienie: aplikacja nie jest podpisana certyfikatem Apple Developer ani notaryzowana, więc macOS ją zablokuje komunikatem „Nie można otworzyć Sift” / „Apple nie może zweryfikować…”. Żeby ją odblokować:
   - spróbuj otworzyć Sift raz (kliknij **Gotowe** w komunikacie),
   - otwórz **Ustawienia systemowe → Prywatność i ochrona**, przewiń w dół do sekcji **Ochrona** i kliknij **„Otwórz mimo to”**, potem potwierdź hasłem lub Touch ID.

   Albo jednym poleceniem w Terminalu:
   ```bash
   xattr -dr com.apple.quarantine /Applications/Sift.app
   ```
5. Nadaj **Pełny dostęp do dysku** — patrz [niżej](#nadawanie-pełnego-dostępu-do-dysku-full-disk-access).

### Sposób 2: skrypt instalacyjny (ze źródeł)

Wymaga **Xcode** (z App Store) i [Homebrew](https://brew.sh) (skrypt sam doinstaluje XcodeGen).

```bash
git clone https://github.com/gaddlyfr/Sift.git
cd Sift
./scripts/install.sh
```

Skrypt zbuduje wersję Release (universal: Apple Silicon + Intel) w katalogu tymczasowym, skopiuje ją do `/Applications` (albo `~/Applications`, jeśli brak uprawnień zapisu) i uruchomi. Aplikacja zbudowana lokalnie nie jest blokowana przez Gatekeepera.

### Sposób 3: ręczne budowanie (dla programistów)

Wymagania: macOS 14+, Xcode 15.3+ (Swift 5.10+), [XcodeGen](https://github.com/yonaskolb/XcodeGen).

```bash
brew install xcodegen                                  # jednorazowo
xcodegen generate                                      # generuje Sift.xcodeproj
xcodebuild -scheme Sift -configuration Debug build
open build/Debug/Sift.app
```

Testy:

```bash
xcodebuild -scheme Sift test
```

Albo wszystko naraz (generowanie, build, testy, tylko błędy i podsumowanie):

```bash
./scripts/check.sh
```

Wersja Release jako universal binary:

```bash
xcodebuild -scheme Sift -configuration Release -destination 'generic/platform=macOS' build
# wynik: build/Release/Sift.app
```

> `Sift.xcodeproj` jest generowany z `project.yml` i nie trafia do repozytorium. Zmiany w konfiguracji projektu wprowadzaj w `project.yml`.

## Nadawanie „Pełnego dostępu do dysku” (Full Disk Access)

Sift nie jest sandboxowany i potrzebuje dostępu do `~/Library`, żeby przeskanować cache i pozostałości po aplikacjach. Przy starcie aplikacja sprawdza uprawnienie i — jeśli go brak — pokazuje ekran z instrukcją.

1. Otwórz **Ustawienia systemowe → Prywatność i ochrona → Pełny dostęp do dysku**
   (albo kliknij „Otwórz Ustawienia systemowe” na ekranie powitalnym Sift).
2. Kliknij **+**, wskaż `Sift.app` w folderze Aplikacje i włącz przełącznik.
3. Wróć do Sift i kliknij **„Sprawdź ponownie”**. Jeśli system o to poprosi, uruchom aplikację ponownie.

**Po aktualizacji lub przebudowaniu:** aplikacja jest podpisywana ad hoc, więc każda nowa wersja ma inny podpis i macOS może „zapomnieć” uprawnienie. Wtedy wyłącz i włącz przełącznik przy Sift albo usuń wpis (−) i dodaj aplikację ponownie.

Bez Full Disk Access można kontynuować („Kontynuuj z ograniczonym dostępem”) — wtedy chronione katalogi są pomijane, a błędy dostępu trafiają do raportu zamiast powodować awarię.

## Rozwiązywanie problemów

**`resource fork, Finder information, or similar detritus not allowed` / `Command CodeSign failed`**

Projekt leży w folderze synchronizowanym z iCloud Drive (np. Biurko lub Dokumenty), który dokleja do plików atrybuty Findera, a `codesign` ich nie akceptuje. Rozwiązania:

- zaktualizuj repozytorium (`git pull`) i uruchom ponownie `./scripts/install.sh` — skrypt buduje w katalogu tymczasowym i sam czyści atrybuty,
- albo sklonuj projekt poza iCloud, np. do `~/Developer`:
  ```bash
  mkdir -p ~/Developer && cd ~/Developer
  git clone https://github.com/gaddlyfr/Sift.git && cd Sift
  ./scripts/install.sh
  ```
- przy ręcznym budowaniu wyczyść atrybuty i build: `xattr -cr . && rm -rf build`, a potem zbuduj ponownie.

**„Nie można otworzyć Sift” / „Apple nie może zweryfikować…”** — patrz krok 4 w [Sposobie 1](#sposób-1-gotowa-aplikacja-najprostszy).

**Ikona w Docku jest pustym szablonem** — macOS ma w pamięci podręcznej starą wersję. Zamknij Sift i wykonaj:
```bash
/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -f /Applications/Sift.app
killall Dock
```

**Brak dostępu do plików mimo nadania uprawnienia** — po aktualizacji wyłącz i włącz przełącznik Sift w „Pełny dostęp do dysku”.

## Odinstalowanie Sift

```bash
rm -rf /Applications/Sift.app
rm -rf ~/Library/Application\ Support/Sift      # historia czyszczeń
defaults delete com.local.sift                   # ustawienia
```

Usuń też wpis Sift z **Ustawienia systemowe → Prywatność i ochrona → Pełny dostęp do dysku**.

## Bezpieczeństwo

- **Domyślnie wszystko trafia do Kosza** (`FileManager.trashItem`). Trwałe usuwanie tylko po włączeniu w Ustawieniach, z dodatkowym potwierdzeniem.
- **`SafetyGuard`** (`Sift/Services/SafetyGuard.swift`) sprawdza każdą ścieżkę przed usunięciem. Twarde blokady:
  `/System`, `/usr`, `/bin`, `/sbin`, `/private/var/db`, `/Library/Apple` i inne lokalizacje systemowe; aplikacje `com.apple.*`; pęki kluczy; iCloud (`~/Library/Mobile Documents`); Poczta; Wiadomości; biblioteki Zdjęć; dokumenty i zdjęcia (przy automatycznym czyszczeniu); kontenery uruchomionych aplikacji; wykluczenia użytkownika; same katalogi-korzenie (`~/Library/Caches`, `~/Downloads`…). Ścieżki są normalizowane (`..`, wielkość liter), a symlinki rozwiązywane — oba warianty muszą przejść kontrolę.
- Zawsze pokazywane jest podsumowanie przed usunięciem czegokolwiek. Elementy ryzykowne (stare pobrane pliki, nieużywane aplikacje, archiwa Xcode, cache uruchomionych aplikacji) są domyślnie odznaczone.
- Skanery nie podążają za symlinkami. Błędy uprawnień są pomijane i raportowane.
- Operacje administracyjne (Konserwacja) używają `NSAppleScript` z `do shell script … with administrator privileges` — hasło wpisujesz w systemowym oknie, Sift go nie widzi i nie przechowuje.
- Brak telemetrii. Sieć: własne aktualizacje Sift z GitHuba (instalują się same, gdy Sift niczego nie skanuje; można wyłączyć) oraz — po włączeniu — sprawdzanie wersji innych aplikacji.

## Dane lokalne

- Ustawienia: `UserDefaults` (`com.local.sift`)
- Historia czyszczeń: `~/Library/Application Support/Sift/history.json`

## Struktura

```
Sift/
├── project.yml                 konfiguracja XcodeGen
├── Sift/
│   ├── App/                    SiftApp, AppState
│   ├── Theme/                  paleta, odstępy, komponenty bazowe (karty, przyciski, pierścienie)
│   ├── Views/                  ekrany i komponenty UI
│   ├── ViewModels/             @Observable, @MainActor
│   ├── Services/               skanery, SafetyGuard, TrashService, launchd, konserwacja…
│   ├── Models/
│   └── Resources/              Assets.xcassets, Info.plist, Localizable.xcstrings
├── SiftTests/              testy jednostkowe (pliki tylko w katalogach tymczasowych)
└── scripts/
    ├── install.sh              buduje Release i instaluje w /Applications
    ├── check.sh                generowanie projektu + build + testy
    ├── generate_icon.swift     generuje ikonę aplikacji do AppIcon.appiconset
    └── update_strings.py       aktualizuje Localizable.xcstrings z kluczy wyemitowanych przez kompilator
```

## Lokalizacja

Językiem źródłowym jest **polski** (klucze w kodzie to polskie teksty), drugim — **angielski**. Po dodaniu nowych tekstów do UI:

```bash
xcodebuild -scheme Sift -configuration Debug build
python3 -I scripts/update_strings.py     # dopisuje nowe klucze, wypisuje brakujące tłumaczenia EN
```

Brakujące tłumaczenia dodaj w słowniku `EN` w skrypcie albo bezpośrednio w `Localizable.xcstrings` w Xcode.

## Ikona

```bash
swift scripts/generate_icon.swift Sift/Resources/Assets.xcassets/AppIcon.appiconset
```

## Licencja

MIT — szczegóły w pliku [LICENSE](LICENSE).
