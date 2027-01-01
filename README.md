# Watschel

Eine kleine Pixel-Entenfamilie, die auf deinen Mac-Fenstern wohnt. Sie watschelt, schläft, frisst Brot und lässt sich streicheln.

Streicheln, antippen, tragen: Jede Ente reagiert. Im Winter bleibt Schnee auf den Fenstern liegen, daraus lassen sich Kugeln rollen, werfen und zu Schneemännern stapeln.

Jede Ente hat ihren eigenen Look: Mützen und Schals passend zur Jahreszeit, aus der Ankleide oder selbst gemalt. Eigene Teile lassen sich als Datei teilen, ein Doppelklick darauf legt sie in die Ankleide.

macOS 15 oder neuer, Mac mit Apple-Chip. Braucht keine Berechtigungen. Geht nur ins Internet, um einmal am Tag bei GitHub nach Updates zu sehen (abschaltbar).

## Bauen

```sh
./build.sh && open build/Watschel.app
```

Die Logik lässt sich auch ohne Mac testen: `./test.sh` (braucht Docker).

## Installieren

`Watschel.dmg` vom [neuesten Release](https://github.com/LeonSnajdr/watschel/releases/latest) laden, Watschel in den Programme-Ordner ziehen und dort öffnen. Die App ist nicht bei Apple registriert, deshalb beim ersten Mal:

1. Warnung mit „Fertig“ schließen (nicht „In den Papierkorb legen“).
2. Systemeinstellungen → Datenschutz & Sicherheit, ganz nach unten scrollen, „Dennoch öffnen“.
3. Nochmal „Dennoch öffnen“ und mit Touch ID oder Passwort bestätigen.

Danach wohnt oben in der Menüleiste eine kleine Ente, darin steckt alles Weitere. Updates kommen direkt in der App.

## Neue Version veröffentlichen

Text in `release-notes.txt` anpassen, committen, dann `git tag v1.1.0 && git push origin v1.1.0`. Der Rest passiert auf GitHub. Der private Update-Schlüssel liegt als Secret `SPARKLE_PRIVATE_KEY` im Repo.
