#!/usr/bin/env python3
"""Aktualizuje Sift/Resources/Localizable.xcstrings na podstawie kluczy wyemitowanych przez kompilator.

Użycie (po zbudowaniu projektu):
    python3 -I scripts/update_strings.py

- Dodaje nowe klucze (PL to język źródłowy — klucz jest tekstem polskim).
- Zachowuje istniejące tłumaczenia; brakujące EN uzupełnia ze słownika EN poniżej.
- Dla wybranych kluczy dodaje polskie i angielskie formy liczby mnogiej.
- Klucze, których nie ma już w kodzie, oznacza jako "stale".
"""
import glob
import json
import os
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
CATALOG = os.path.join(ROOT, "Sift/Resources/Localizable.xcstrings")
STRINGSDATA = os.path.join(ROOT, "build/Sift.build/*/Sift.build/Objects-normal/*/*.stringsdata")

EN = {
    "%@ z %@": "%1$@ of %2$@",
    "%lld": "%lld",
    "%lld procent": "%lld percent",
    "%lld · %@": "%1$lld · %2$@",
    "(kontener)": "(container)",
    "**Agenci** (LaunchAgents) to programy pomocnicze uruchamiane po zalogowaniu — np. aktualizatory, synchronizacja, ikony w pasku menu.": "**Agents** (LaunchAgents) are helper programs started after you log in — e.g. updaters, sync tools, menu bar icons.",
    "**Demony** (LaunchDaemons) działają w tle niezależnie od zalogowanego użytkownika, z uprawnieniami systemu.": "**Daemons** (LaunchDaemons) run in the background regardless of the logged-in user, with system privileges.",
    "Agenci systemowi": "System agents",
    "Agenci użytkownika": "User agents",
    "Anulowano przez użytkownika.": "Cancelled by the user.",
    "Anuluj": "Cancel",
    "Aplikacja": "App",
    "Aplikacja Apple — chroniona": "Apple app — protected",
    "Aplikacja jest uruchomiona": "The app is running",
    "Aplikacje (bundle id)": "Apps (bundle ID)",
    "Aplikacje dodane jako elementy logowania (SMAppService) są zarządzane przez system. Każda aplikacja może sterować tylko własnym wpisem — pozostałe zmienisz w Ustawieniach systemowych.": "Apps added as login items (SMAppService) are managed by the system. Each app can only control its own entry — change the others in System Settings.",
    "Aplikacje nieotwierane dłużej niż:": "Apps not opened for longer than:",
    "Aplikacje nieotwierane od dawna — tylko sugestie.": "Apps you haven't opened in a long time — suggestions only.",
    "Archiwa": "Archives",
    "Archiwa zawierają symbole do analizy awarii — usuń tylko, jeśli ich nie potrzebujesz": "Archives contain symbols for crash analysis — remove only if you don't need them",
    "Archiwum: %@": "Archive: %@",
    "Bateria": "Battery",
    "Bez tego uprawnienia nie można przeskanować cache, logów ani pozostałości po aplikacjach w ~/Library. Sift działa wyłącznie lokalnie — nie łączy się z internetem.": "Without this permission caches, logs and app leftovers in ~/Library can't be scanned. Sift works entirely locally — it never connects to the internet.",
    "Brak aplikacji": "No apps",
    "Brak danych o użyciu": "No usage data",
    "Brak dużych plików": "No large files",
    "Brak elementów.": "No items.",
    "Brak wykluczonych aplikacji.": "No excluded apps.",
    "Brak wykluczonych ścieżek.": "No excluded paths.",
    "Brak wyników skanu": "No scan results",
    "Cache Homebrew, npm, pip i Yarn.": "Homebrew, npm, pip and Yarn caches.",
    "Cache Safari, Chrome, Firefox, Arc, Edge i Brave. Historia i hasła pozostają nietknięte.": "Safari, Chrome, Firefox, Arc, Edge and Brave caches. History and passwords stay untouched.",
    "Cache przeglądarek": "Browser caches",
    "Cache użytkownika": "User caches",
    "Chroniona": "Protected",
    "Co to jest?": "What is this?",
    "Co to są agenci i demony?": "What are agents and daemons?",
    "Czas pracy": "Uptime",
    "Czyszczenie": "Cleanup",
    "Czyszczenie…": "Cleaning…",
    "Częściowo zaznaczone": "Partially selected",
    "Dane osobiste — chronione": "Personal data — protected",
    "Data": "Date",
    "Deinstalator": "Uninstaller",
    "Demony systemowe": "System daemons",
    "DerivedData, archiwa, niedostępne symulatory, cache SPM i CocoaPods.": "DerivedData, archives, unavailable simulators, SPM and CocoaPods caches.",
    "Dodaj aplikację…": "Add app…",
    "Dodaj folder lub plik…": "Add folder or file…",
    "Duże pliki": "Large files",
    "Dysk": "Disk",
    "Działa": "Running",
    "Dzienniki i raporty awarii aplikacji.": "App logs and crash reports.",
    "Elementy logowania": "Login items",
    "Elementy startowe": "Startup items",
    "Elementy systemowe są tylko do odczytu.": "System items are read-only.",
    "Elementy trafią do Kosza (oprócz zawartości Kosza i symulatorów).": "Items will be moved to the Trash (except Trash contents and simulators).",
    "Elementy w Koszu — zostaną usunięte trwale.": "Items in the Trash — they will be deleted permanently.",
    "Elementy zostaną usunięte trwale.": "Items will be deleted permanently.",
    "Foldery i pliki": "Folders and files",
    "Gdy wyszukiwanie nie znajduje plików. Indeksowanie potrwa nawet kilka godzin.": "When search can't find files. Indexing may take several hours.",
    "Gotowe": "Done",
    "Gotowe %@": "Done %@",
    "Historia czyszczeń": "Cleanup history",
    "Historia jest pusta.": "History is empty.",
    "Inne": "Other",
    "Jedno kliknięcie przeskanuje system. Nic nie zostanie usunięte bez Twojego potwierdzenia.": "One click scans your system. Nothing is removed without your confirmation.",
    "Jedno kliknięcie, żeby znaleźć zbędne pliki. Zawsze zobaczysz podsumowanie przed usunięciem.": "One click to find unneeded files. You'll always see a summary before anything is removed.",
    "Jeszcze nie czyszczono": "No cleanups yet",
    "Katalog chroniony": "Protected folder",
    "Kliknij kategorię po lewej, żeby zobaczyć jej zawartość.": "Click a category on the left to see its contents.",
    "Kliknij „Optymalizuj”, aby zacząć.": "Click “Optimize” to get started.",
    "Kliknij „Otwórz Ustawienia systemowe” poniżej.": "Click “Open System Settings” below.",
    "Kod wyjścia %d": "Exit code %d",
    "Konserwacja": "Maintenance",
    "Kontynuuj z ograniczonym dostępem": "Continue with limited access",
    "Kosz": "Trash",
    "Logi": "Logs",
    "Lokalizacja systemowa — chroniona": "System location — protected",
    "MB": "MB",
    "Sift": "Sift",
    "Sift działa w pełni lokalnie: bez telemetrii i bez połączeń z internetem.": "Sift works fully locally: no telemetry and no internet connections.",
    "Sift potrzebuje pełnego dostępu do dysku": "Sift needs Full Disk Access",
    "Miejsce zostanie odzyskane po opróżnieniu Kosza.": "The space will be reclaimed when you empty the Trash.",
    "Na baterii": "On battery",
    "Naprawia zduplikowane pozycje w menu „Otwórz za pomocą” i złe ikony.": "Fixes duplicate entries in the “Open With” menu and wrong icons.",
    "Narzędzia": "Tools",
    "Narzędzia deweloperskie": "Developer tools",
    "Narzędzia naprawcze macOS. Operacje oznaczone kłódką poproszą o hasło administratora w systemowym oknie.": "macOS repair tools. Operations marked with a lock will ask for an administrator password in the system dialog.",
    "Nazwa": "Name",
    "Nie udało się przygotować skryptu.": "Couldn't prepare the script.",
    "Nie udało się zmienić elementu": "Couldn't change the item",
    "Nie znaleziono aplikacji pasujących do wyszukiwania.": "No apps match your search.",
    "Nie znaleziono niczego do usunięcia.": "Nothing to remove was found.",
    "Nie znaleziono plików powyżej progu. Próg możesz zmienić w Ustawieniach.": "No files above the threshold were found. You can change the threshold in Settings.",
    "Nie znaleziono pozostałości.": "No leftovers found.",
    "Nie znaleziono programu: %@": "Program not found: %@",
    "Niedostępne symulatory (%lld)": "Unavailable simulators (%lld)",
    "Nieprawidłowa ścieżka": "Invalid path",
    "Nieużywane aplikacje": "Unused apps",
    "Niezaznaczone": "Not selected",
    "Nieznany błąd": "Unknown error",
    "OK": "OK",
    "Obrazy dysków": "Disk images",
    "Od ostatniego uruchomienia": "Since last restart",
    "Odbuduj bazę Launch Services": "Rebuild Launch Services database",
    "Odinstaluj": "Uninstall",
    "Odinstaluj…": "Uninstall…",
    "Odznacz wszystko": "Deselect all",
    "Odśwież": "Refresh",
    "Opróżnij cache DNS": "Flush DNS cache",
    "Optymalizuj": "Optimize",
    "Ostatnie czyszczenie": "Last cleanup",
    "Ostatnie użycie": "Last used",
    "Ostatnio użyta: %@": "Last used: %@",
    "Ostatnio: %@": "Last: %@",
    "Otwiera panel Pełny dostęp do dysku w Ustawieniach systemowych": "Opens the Full Disk Access pane in System Settings",
    "Otwiera podsumowanie Smart Scan z przyciskiem czyszczenia": "Opens the Smart Scan summary with the clean button",
    "Otwórz Elementy logowania": "Open Login Items",
    "Otwórz Kosz": "Open Trash",
    "Otwórz Ustawienia systemowe": "Open System Settings",
    "Pamięć RAM": "Memory",
    "Pełny dostęp do dysku: brak": "Full Disk Access: not granted",
    "Pełny dostęp do dysku: przyznany": "Full Disk Access: granted",
    "Pliki podręczne aplikacji — zostaną odtworzone w razie potrzeby.": "App cache files — they will be recreated when needed.",
    "Pliki tymczasowe": "Temporary files",
    "Pliki tymczasowe starsze niż 3 dni.": "Temporary files older than 3 days.",
    "Pliki w Pobranych nieużywane dłużej niż:": "Files in Downloads unused for longer than:",
    "Pliki w Pobranych, nieużywane od dawna. Sprawdź przed usunięciem!": "Files in Downloads unused for a long time. Review before removing!",
    "Pliki większe niż %@ w katalogu domowym (bez ~/Library).": "Files larger than %@ in your home folder (excluding ~/Library).",
    "Podłączona do zasilania": "Plugged in",
    "Pokazuj pliki większe niż:": "Show files larger than:",
    "Pokazuje listę plików do usunięcia przed potwierdzeniem": "Shows the list of files to remove before confirming",
    "Pokaż plik": "Show file",
    "Pokaż w Finderze": "Show in Finder",
    "Pomaga, gdy strony się nie ładują po zmianie DNS lub sieci.": "Helps when websites don't load after a DNS or network change.",
    "Poniższe elementy zostaną %@. Odznacz pozostałości, które chcesz zachować.": "The items below will be %@. Deselect leftovers you want to keep.",
    "Poza dozwolonym obszarem": "Outside the allowed area",
    "Presja pamięci: krytyczna": "Memory pressure: critical",
    "Presja pamięci: normalna": "Memory pressure: normal",
    "Presja pamięci: podwyższona": "Memory pressure: elevated",
    "Procesor": "CPU",
    "Progi": "Thresholds",
    "Programy uruchamiane automatycznie przy logowaniu i starcie systemu.": "Programs launched automatically at login and system startup.",
    "Przebuduj indeks Spotlight": "Rebuild Spotlight index",
    "Przegląd": "Overview",
    "Przeglądarka jest uruchomiona — zamknij ją przed czyszczeniem": "The browser is running — quit it before cleaning",
    "Przejdź do podsumowania": "Go to summary",
    "Przeniesiono %lld, pominięto %lld.": "Moved %1$lld, skipped %2$lld.",
    "Przeniesiono do Kosza": "Moved to Trash",
    "Przenieś do Kosza": "Move to Trash",
    "Przenieść do Kosza?": "Move to Trash?",
    "Przenoś do Kosza": "Move to Trash",
    "Przeskanowano: %@": "Scanned: %@",
    "Przeskanuj katalog domowy, aby znaleźć wideo, archiwa i obrazy dysków zajmujące najwięcej miejsca.": "Scan your home folder to find the videos, archives and disk images taking up the most space.",
    "Przy starcie": "At load",
    "Przygotowywanie skanowania…": "Preparing scan…",
    "Pulpit": "Dashboard",
    "Rozmiar": "Size",
    "Rozpoczyna Smart Scan systemu": "Starts a Smart Scan of the system",
    "Rozważ ponowne uruchomienie": "Consider restarting",
    "Rozwiń %@": "Expand %@",
    "Skanowanie systemu…": "Scanning system…",
    "Skanuj": "Scan",
    "Skanuj ponownie": "Scan again",
    "Smart Scan": "Smart Scan",
    "Sortuj": "Sort",
    "Sprawdź": "Review",
    "Sprawdź ponownie": "Check again",
    "Stan Twojego Maca na żywo": "Your Mac's status, live",
    "Stare pobrane pliki": "Old downloads",
    "Szczegóły wszystkich kategorii z ostatniego skanu.": "Details of all categories from the last scan.",
    "Szukaj aplikacji": "Search apps",
    "Szybki podgląd": "Quick Look",
    "Tryb usuwania": "Removal mode",
    "Tych ścieżek i aplikacji Sift nigdy nie ruszy.": "Sift will never touch these paths and apps.",
    "Tylko odczyt": "Read-only",
    "Uprawnienia i prywatność": "Permissions & privacy",
    "Uruchamiaj Sift po zalogowaniu": "Open Sift at login",
    "Uruchamiane dla każdego użytkownika. Tylko do odczytu.": "Launched for every user. Read-only.",
    "Uruchamiane po zalogowaniu, tylko dla Ciebie. Możesz je włączać i wyłączać.": "Launched after you log in, just for you. You can turn them on and off.",
    "Uruchom": "Run",
    "Uruchom skanowanie, żeby zobaczyć, co można bezpiecznie usunąć.": "Run a scan to see what can be safely removed.",
    "Uruchom: %@": "Run: %@",
    "Uruchomione: %@. Zamknij je przed deinstalacją.": "Running: %@. Quit them before uninstalling.",
    "Ustawienia": "Settings",
    "Usunąć trwale?": "Delete permanently?",
    "Usuwa zaznaczone elementy": "Removes the selected items",
    "Usuwanie": "Removal",
    "Usuń aplikacje razem z ich pozostałościami w ~/Library.": "Remove apps together with their leftovers in ~/Library.",
    "Usuń trwale": "Delete permanently",
    "Usuń wykluczenie %@": "Remove exclusion %@",
    "Usługi działające w tle z uprawnieniami systemu. Tylko do odczytu.": "Background services running with system privileges. Read-only.",
    "Uwaga: elementów nie będzie można odzyskać. Przed każdym czyszczeniem pojawi się dodatkowe potwierdzenie.": "Warning: items can't be recovered. An extra confirmation will appear before every cleanup.",
    "Użycie procesora": "CPU usage",
    "W sekcji „Pełny dostęp do dysku” włącz przełącznik przy Sift (lub dodaj aplikację przyciskiem „+”).": "In “Full Disk Access”, turn on the switch next to Sift (or add the app with the “+” button).",
    "W toku…": "In progress…",
    "W ustawieniach włączono trwałe usuwanie. Zaznaczonych elementów (%@) nie będzie można odzyskać z Kosza.": "Permanent deletion is enabled in Settings. The selected items (%@) can't be recovered from the Trash.",
    "Wczytywanie aplikacji…": "Loading apps…",
    "Wczytywanie…": "Loading…",
    "Wideo": "Video",
    "Wróć tutaj i kliknij „Sprawdź ponownie”. Jeśli system o to poprosi, uruchom Sift ponownie.": "Come back here and click “Check again”. If the system asks, relaunch Sift.",
    "Wszystko czyste": "All clean",
    "Wybierz kategorię": "Choose a category",
    "Wyczyścić historię?": "Clear history?",
    "Wyczyść": "Clear",
    "Wyczyść %@": "Clean %@",
    "Wyczyść historię": "Clear history",
    "Wyklucz": "Exclude",
    "Wykluczenia": "Exclusions",
    "Wykluczona w ustawieniach": "Excluded in Settings",
    "Wykluczone w ustawieniach": "Excluded in Settings",
    "Wymaga hasła administratora": "Requires administrator password",
    "Wyniki skanowania": "Scan results",
    "Wyłączenie agenta użytkownika zatrzymuje go teraz (`launchctl bootout`) i zapobiega uruchamianiu przy kolejnym logowaniu. Możesz go w każdej chwili włączyć ponownie — plik nie jest usuwany.": "Turning off a user agent stops it now (`launchctl bootout`) and prevents it from starting at your next login. You can turn it back on at any time — the file is not deleted.",
    "Włącz %@": "Enable %@",
    "Xcode": "Xcode",
    "Zajęte %@ z %@": "%1$@ of %2$@ used",
    "Zalecane. Usunięte elementy możesz przywrócić z Kosza.": "Recommended. You can restore removed items from the Trash.",
    "Zamknij aplikacje": "Quit apps",
    "Zatrzymaj": "Stop",
    "Zawsze aktywny": "Always on",
    "Zaznacz %@": "Select %@",
    "Zaznaczone": "Selected",
    "Zaznaczono %lld · %@": "Selected %1$lld · %2$@",
    "Zaznaczono: %lld": "Selected: %lld",
    "Znajdź duże pliki": "Find large files",
    "Znaleziono %@ w %lld kategoriach. Ryzykowne elementy są domyślnie odznaczone.": "Found %1$@ in %2$lld categories. Risky items are deselected by default.",
    "Zwalnia pamięć podręczną dysku w RAM. Efekt jest chwilowy.": "Frees the disk cache held in RAM. The effect is temporary.",
    "Zwiń %@": "Collapse %@",
    "Zwolnij pamięć RAM": "Free up RAM",
    "Zwolniono miejsce": "Space freed",
    "dni": "days",
    "launchctl: %@": "launchctl: %@",
    "pominięto %lld": "%lld skipped",
    "przeniesione do Kosza": "moved to the Trash",
    "usunięte trwale": "deleted permanently",
    "wolne": "free",
    "z %@": "of %@",
    "z %@ · %lld el.": "of %1$@ · %2$lld items",
    "~/%@": "~/%@",
    "Miesiące": "Months",
    "Okres": "Period",
    "Okres wykresu": "Chart period",
    "Ostatnie 12 miesięcy: %@": "Last 12 months: %@",
    "Ostatnie 12 tygodni: %@": "Last 12 weeks: %@",
    "Tygodnie": "Weeks",
    "Zwolnione miejsce": "Space freed",
    "Zwolniono": "Freed",
    "Pliki do przeniesienia do Kosza: %lld (%@). Możesz je stamtąd przywrócić.": "Files to move to the Trash: %1$lld (%2$@). You can restore them from there.",
    "Ładowanie": "Charging",
    "Łącznie: %@": "Total: %@",
}

# Formy liczby mnogiej: klucz -> (pl: {one, few, many, other}, en: {one, other})
PLURALS = {
    "%lld operacji": (
        {"one": "%lld operacja", "few": "%lld operacje", "many": "%lld operacji", "other": "%lld operacji"},
        {"one": "%lld operation", "other": "%lld operations"},
    ),
    "Usunięto %lld elementów": (
        {"one": "Usunięto %lld element", "few": "Usunięto %lld elementy", "many": "Usunięto %lld elementów", "other": "Usunięto %lld elementu"},
        {"one": "Removed %lld item", "other": "Removed %lld items"},
    ),
    "Zaznaczono %lld elementów": (
        {"one": "Zaznaczono %lld element", "few": "Zaznaczono %lld elementy", "many": "Zaznaczono %lld elementów", "other": "Zaznaczono %lld elementu"},
        {"one": "%lld item selected", "other": "%lld items selected"},
    ),
    "Pominięto %lld elementów": (
        {"one": "Pominięto %lld element", "few": "Pominięto %lld elementy", "many": "Pominięto %lld elementów", "other": "Pominięto %lld elementu"},
        {"one": "Skipped %lld item", "other": "Skipped %lld items"},
    ),
    "Przeniesiono %lld plików do Kosza.": (
        {"one": "Przeniesiono %lld plik do Kosza.", "few": "Przeniesiono %lld pliki do Kosza.", "many": "Przeniesiono %lld plików do Kosza.", "other": "Przeniesiono %lld pliku do Kosza."},
        {"one": "Moved %lld file to the Trash.", "other": "Moved %lld files to the Trash."},
    ),
    "Przeskanowano %lld plików…": (
        {"one": "Przeskanowano %lld plik…", "few": "Przeskanowano %lld pliki…", "many": "Przeskanowano %lld plików…", "other": "Przeskanowano %lld pliku…"},
        {"one": "Scanned %lld file…", "other": "Scanned %lld files…"},
    ),
    "Odinstaluj %lld aplikacji": (
        {"one": "Odinstaluj %lld aplikację", "few": "Odinstaluj %lld aplikacje", "many": "Odinstaluj %lld aplikacji", "other": "Odinstaluj %lld aplikacji"},
        {"one": "Uninstall %lld app", "other": "Uninstall %lld apps"},
    ),
    "…oraz %lld kolejnych elementów": (
        {"one": "…oraz %lld kolejny element", "few": "…oraz %lld kolejne elementy", "many": "…oraz %lld kolejnych elementów", "other": "…oraz %lld kolejnego elementu"},
        {"one": "…and %lld more item", "other": "…and %lld more items"},
    ),
    "Przeszukano %lld folderów…": (
        {"one": "Przeszukano %lld folder…", "few": "Przeszukano %lld foldery…", "many": "Przeszukano %lld folderów…", "other": "Przeszukano %lld folderu…"},
        {"one": "Searched %lld folder…", "other": "Searched %lld folders…"},
    ),
    "Usunięto %lld plików": (
        {"one": "Usunięto %lld plik", "few": "Usunięto %lld pliki", "many": "Usunięto %lld plików", "other": "Usunięto %lld pliku"},
        {"one": "Removed %lld file", "other": "Removed %lld files"},
    ),
    "%lld razy": (
        {"one": "%lld raz", "few": "%lld razy", "many": "%lld razy", "other": "%lld razy"},
        {"one": "%lld time", "other": "%lld times"},
    ),
}

# Klucze z kilkoma argumentami: liczba mnoga przez `substitutions` (tylko pierwszy argument się odmienia).
SUBSTITUTIONS = {
    "Zaznaczono %lld elementów · %@": (
        "%#@items@ · %2$@",
        {"one": "Zaznaczono %arg element", "few": "Zaznaczono %arg elementy", "many": "Zaznaczono %arg elementów", "other": "Zaznaczono %arg elementu"},
        {"one": "%arg item selected", "other": "%arg items selected"},
    ),
}

def unit(value):
    return {"stringUnit": {"state": "translated", "value": value}}


def plural(forms):
    return {"variations": {"plural": {k: unit(v) for k, v in forms.items()}}}


def substituted(template, forms):
    return {
        "stringUnit": {"state": "translated", "value": template},
        "substitutions": {
            "items": {
                "argNum": 1,
                "formatSpecifier": "lld",
                "variations": {"plural": {k: unit(v) for k, v in forms.items()}},
            }
        },
    }


def main():
    extra = os.path.join(ROOT, "scripts/translations_en.json")
    if os.path.exists(extra):
        with open(extra, encoding="utf-8") as handle:
            EN.update(json.load(handle))
    files = glob.glob(STRINGSDATA)
    if not files:
        sys.exit("Brak plików .stringsdata — najpierw zbuduj projekt (xcodebuild … build).")

    keys = set()
    for path in files:
        with open(path, encoding="utf-8") as handle:
            data = json.load(handle)
        for entries in data.get("tables", {}).values():
            for entry in entries:
                if entry["key"]:
                    keys.add(entry["key"])

    catalog = {"sourceLanguage": "pl", "strings": {}, "version": "1.0"}
    if os.path.exists(CATALOG):
        with open(CATALOG, encoding="utf-8") as handle:
            catalog = json.load(handle)

    strings = catalog.setdefault("strings", {})
    missing_en = []
    for key in sorted(keys | set(strings)):
        entry = strings.setdefault(key, {})
        if key not in keys:
            entry["extractionState"] = "stale"
            continue
        entry.pop("extractionState", None)
        localizations = entry.setdefault("localizations", {})
        if key in PLURALS:
            localizations.setdefault("pl", plural(PLURALS[key][0]))
            localizations.setdefault("en", plural(PLURALS[key][1]))
        elif key in SUBSTITUTIONS:
            template, pl_forms, en_forms = SUBSTITUTIONS[key]
            localizations.setdefault("pl", substituted(template, pl_forms))
            localizations.setdefault("en", substituted(template, en_forms))
        elif "en" not in localizations:
            if key in EN:
                localizations["en"] = unit(EN[key])
            else:
                missing_en.append(key)
        if not localizations:
            entry.pop("localizations")

    with open(CATALOG, "w", encoding="utf-8") as handle:
        json.dump(catalog, handle, ensure_ascii=False, indent=2, sort_keys=True)
        handle.write("\n")

    print(f"Kluczy: {len(keys)}; brak tłumaczenia EN: {len(missing_en)}")
    for key in missing_en:
        print("  -", repr(key))


if __name__ == "__main__":
    main()
