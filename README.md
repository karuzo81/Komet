# Komet

Ein werbefreies Arcade-Spiel fürs iPhone. Ziel ist es, mit einer einzigen Ballserie möglichst viele Blöcke abzuräumen. Komet läuft offline und speichert Spielstand, Rekord und Designauswahl auf dem Gerät.

<p>
  <img src="Docs/Bergsee.png" width="32%" alt="Zielen auf dem Spielfeld mit Bergsee">
  <img src="Docs/Retro.png" width="32%" alt="Ballserie vor dem Retro-Sonnenuntergang">
  <img src="Docs/Tiefsee.png" width="32%" alt="Kristallblöcke im Tiefsee-Design">
</p>

## Spielprinzip

Ziehe zum Zielen und lass los, um zu schießen. Zum Abbrechen ziehst du den Finger über den oberen Spielfeldrand und lässt dort los. Jeder Treffer senkt den Wert eines Blocks um eins. Ein grünes Plus bringt ab der nächsten Runde einen zusätzlichen Ball.

Der erste Ball, der den Boden erreicht, legt den Startpunkt für die nächste Runde fest. Sobald alle Bälle zurück sind, rücken die Blöcke eine Zeile nach unten. Erreicht ein Block die neunte Zeile, endet das Spiel.

Während der Ballserie kannst du zwischen 1×, 3× und 10× wechseln. Im Pausenmenü lassen sich vier Blockdesigns mit vier Hintergründen kombinieren.

## In Xcode starten

Öffne `Komet.xcodeproj`, wähle das Scheme **Komet** und einen iPhone-Simulator mit iOS 17 oder neuer. Starte das Spiel mit **⌘R**. Das Projekt verwendet SwiftUI und Core Graphics und hat keine externen Paketabhängigkeiten.

Für ein eigenes iPhone kannst du neben `Signing.xcconfig` eine Datei namens `Signing.local.xcconfig` anlegen. Ersetze beide Beispielwerte durch deine Team-ID und eine eindeutige Bundle-ID. Git ignoriert die lokale Datei.

```xcconfig
DEVELOPMENT_TEAM = YOURTEAMID
PRODUCT_BUNDLE_IDENTIFIER = com.example.mykomet
```

## Spielphysik testen

Die Tests prüfen unter anderem die Kollisionen mit Blockkanten und Ecken, die Rundenwechsel und einen Durchlauf mit 10.000 Bällen. Sie laufen im Terminal aus dem Projektordner heraus.

```sh
mkdir -p build
swiftc -D DEBUG -O Komet/Game.swift Tests/GameTests.swift -o build/GameTests
./build/GameTests
```

Die Spiellogik steckt in [Game.swift](Komet/Game.swift), die Darstellung des Spielfelds in [Artwork.swift](Komet/Artwork.swift). [KometApp.swift](Komet/KometApp.swift) enthält die Oberfläche, die Gestensteuerung und die lokale Speicherung.
