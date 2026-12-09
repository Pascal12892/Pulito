<p align="center">
  <img src="Design/AppIcon-1024.png" width="128" alt="MacPutz-Symbol">
</p>

<h1 align="center">MacPutz</h1>

<p align="center">
  Aufräumen, Platz schaffen und den Mac im Blick behalten – mit Symbol in der Menüleiste.<br>
  Lokal, ohne Account, ohne Abo. Gelöscht wird nie endgültig: alles landet im Papierkorb.
</p>

<p align="center">
  <a href="#download">Download</a> ·
  <a href="#funktionen">Funktionen</a> ·
  <a href="#entwicklung">Entwicklung</a> ·
  <a href="#neue-version-veröffentlichen">Neue Version veröffentlichen</a>
</p>

---

## Funktionen

- **Übersicht** – Festplatte, Arbeitsspeicher, Prozessor und Akku auf einen Blick. Dazu ein Balkendiagramm, welche
  Ordner deinen Benutzerordner füllen.
- **Systemmüll** – Benutzer-Caches, Protokolle, Xcode-Daten (DerivedData, Geräte-Support, Simulator-Caches),
  npm-/pip-/Gradle-Caches, alte Installationsdateien (DMG, PKG) in Downloads und Mail-Anhänge. Vor dem Aufräumen
  siehst du jede Datei und wählst selbst aus.
- **Schutz** – Schutzscan in zwei Teilen:
  - *Sicherheitseinstellungen:* Gatekeeper, Systemintegritätsschutz, FileVault, Firewall, Stand von Apples
    Virenschutz XProtect und automatische Sicherheitsupdates – mit Knopf direkt zur passenden Einstellung.
  - *Funde:* bekannte Adware-, Scareware- und Malware-Familien (z. B. Adload, Pirrit, Shlayer, MacKeeper) in
    Hintergrunddiensten, Apps und Library-Ordnern; Dienste, die aus `/tmp`, `/Users/Shared` oder versteckten Ordnern
    starten; Programme mit ungültiger Signatur; verwaiste Dienste; installierte Konfigurationsprofile.
    Funde lassen sich direkt in den Papierkorb verschieben.
  - Kein Ersatz für einen Virenscanner mit Signatur-Datenbank – den Grundschutz übernimmt XProtect.
- **Große Dateien** – Platzfresser ab 100 MB, 500 MB, 1 GB oder 5 GB finden, auf Wunsch nur solche, die seit Monaten
  nicht benutzt wurden.
- **Deinstallieren** – eine App samt ihrer Reste in `~/Library` (Application Support, Caches, Einstellungen,
  Container, gespeicherter Zustand …) entfernen. Apple-Apps werden nicht angezeigt.
- **Autostart** – Hintergrunddienste (LaunchAgents/-Daemons) anzeigen, eigene Agenten entfernen, Anmeldeobjekte
  in den Systemeinstellungen öffnen.
- **Bericht für deine KI** – jede Scan-Ansicht hat einen Knopf **Bericht**, die Übersicht einen **Gesamtbericht**
  (führt fehlende Scans vorher aus). Der Bericht ist Markdown mit Tabellen und einer Anleitung für die KI:
  *Für KI kopieren* und in ChatGPT, Claude & Co. einfügen, oder *Als Datei sichern …* (`.md`) und hochladen.
  Die KI erklärt dann, was einzelne Dateien und Dienste sind und ob man sie löschen kann.
  Enthalten sind nur Namen, Pfade, Größen und Signaturen (Benutzerordner als `~`), keine Dateiinhalte.
  Auch per Terminal: `/Applications/MacPutz.app/Contents/MacOS/MacPutz --report ~/Desktop/bericht.md`
- **Menüleiste** – CPU-Last direkt im Symbol, beim Klick CPU, RAM, freier Speicher, Akku, Systemmüll und Schutzstatus.
- **Automatische Updates** über [Sparkle](https://sparkle-project.org) – neue Versionen kommen von selbst.

### Sicherheit

- Nichts wird endgültig gelöscht: MacPutz verschiebt alles in den **Papierkorb**.
- Systemordner (`/System`, `/usr`, `/bin` …) und die Hauptordner im Benutzerordner werden nie angefasst.
- Vor jedem Aufräumen eine Vorschau und eine Rückfrage.
- Für Mail-Anhänge und manche Container braucht MacPutz **Festplattenvollzugriff**
  (*Systemeinstellungen › Datenschutz & Sicherheit › Festplattenvollzugriff*). Ohne ihn werden diese Ordner einfach übersprungen.

## Download

Die aktuelle Version gibt es unter [Releases](https://github.com/Pascal12892/MacPutz/releases/latest):
`MacPutz-<Version>.dmg` öffnen und MacPutz in „Programme“ ziehen.

MacPutz ist ohne Apple-Entwicklerkonto signiert. Beim ersten Start daher **Rechtsklick › Öffnen** wählen
(oder in *Systemeinstellungen › Datenschutz & Sicherheit* auf „Trotzdem öffnen“ klicken). Danach startet
die App normal und aktualisiert sich selbst.

Voraussetzung: macOS 14 Sonoma oder neuer.

## Entwicklung

Swift Package mit SwiftUI, keine Xcode-Projektdatei nötig.

```bash
swift run                    # zum Ausprobieren (ohne Updater)
Scripts/package-app.sh       # baut build/MacPutz.app und dist/MacPutz-<Version>.dmg
open build/MacPutz.app
```

| Datei | Inhalt |
| --- | --- |
| `Sources/MacPutz/MacPutzApp.swift` | Einstieg: Hauptfenster, Menüleiste, Einstellungen |
| `Sources/MacPutz/SystemMonitor.swift` | CPU, RAM, Speicher, Akku |
| `Sources/MacPutz/Scanners.swift` | Systemmüll, große Dateien, App-Reste, Autostart |
| `Sources/MacPutz/ProtectionScanner.swift` | Schutzscan: Sicherheitseinstellungen, Adware, Signaturen |
| `Sources/MacPutz/Report.swift` | Bericht als Markdown für KI, Export |
| `Sources/MacPutz/FileUtils.swift` | Größen, Papierkorb, geschützte Pfade |
| `Sources/MacPutz/UpdateService.swift` | Sparkle-Updates |
| `Sources/MacPutz/Views/` | Oberfläche |
| `Resources/Info.plist` | Version, Bundle-ID, Update-Feed |
| `appcast.xml` | Update-Liste, die installierte Apps abfragen |

## Neue Version veröffentlichen

1. Änderungen machen und testen.
2. Kurze Notizen schreiben, z. B. `notes.md`:
   ```markdown
   Schnellerer Scan.
   - **Systemmüll:** findet jetzt auch Homebrew-Downloads
   - Fehler beim Deinstallieren behoben
   ```
3. Veröffentlichen:
   ```bash
   Scripts/release.sh 1.1 notes.md
   ```
   Das Skript setzt Version und Build-Nummer, baut die DMG, signiert sie mit dem Update-Schlüssel aus dem
   Schlüsselbund (Konto `de.pascallupo.MacPutz`), trägt sie in `appcast.xml` ein, pusht und legt das
   GitHub-Release an. Installierte Apps finden das Update innerhalb eines Tages von selbst
   (oder sofort über *MacPutz › Nach Updates suchen …*).

> Der private Update-Schlüssel liegt nur im Schlüsselbund dieses Macs. Ohne ihn können keine Updates
> mehr signiert werden – sichern mit
> `.build/artifacts/sparkle/Sparkle/bin/generate_keys --account de.pascallupo.MacPutz -x schluessel.txt`
> (die Datei sicher aufbewahren, nicht ins Repository legen).

## Lizenz

[PolyForm Noncommercial 1.0.0](LICENSE) – frei für private und nicht-kommerzielle Nutzung.
