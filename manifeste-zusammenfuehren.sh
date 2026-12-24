#!/usr/bin/env bash
# SPDX-License-Identifier: BSD-3-Clause
#
# Ein neues Gluon-Firmware-Verzeichnis (z. B. stable) aus zwei vorhandenen
# bauen: alles aus der Basis (z. B. einer aktuellen Gluon-Version), dazu aus
# dem Zusatz (z. B. der letzten Version fuer Geraete, die die Basis nicht mehr
# unterstuetzt) die Modelle, die in der Basis fehlen. Nur Symlinks, die
# Quellen bleiben unangetastet. Fuer jede Gluon-Community nutzbar: erwartet
# wird die uebliche Ablage <wurzel>/<domain>/{sysupgrade,factory,other} oder,
# bei nur einer Domain, flach <wurzel>/{sysupgrade,factory,other}.
# Hilfe: manifeste-zusammenfuehren.sh --help

set -o nounset -o pipefail

hilfe() {
	cat <<'EOT'
manifeste-zusammenfuehren.sh - neues Firmware-Verzeichnis aus Basis + Zusatz
(oder mehreren Zusaetzen) per Symlinks, mit neu erzeugten (unsignierten)
Manifesten.

WAS DAS SKRIPT TUT
  Fuer jeden Domain-Ordner (auch die .key-Varianten), den Basis oder Zusatz
  hat, legt es im Ausgabeverzeichnis an (flache Ablage ohne Domain-Ordner,
  also <wurzel>/sysupgrade: dasselbe direkt in der Wurzel; Basis und Zusatz
  muessen dann beide flach sein). "<domain>-key" im Zusatz gilt als
  "<domain>.key" der Basis und umgekehrt; der Name der Basis bleibt:
    sysupgrade/  Symlinks auf alle Images der Basis, dazu die Images des
                 Zusatzes fuer Modelle, die im Basis-Manifest NICHT stehen
                 (Vergleich ueber den Modellnamen, also auch ueber die
                 Alias-Zeilen, die Gluon ins Manifest schreibt).
                 Dazu ein neues <branch>.manifest:
                   - Kopf BRANCH=<branch>, DATE=jetzt (oder frueher, siehe
                     -d), PRIORITY aus der Basis
                   - alle 5-Feld-Zeilen der Basis und der ergaenzten Zusatz-
                     Modelle: <modell> <version> <sha256> <groesse> <datei>
                   - fuer Modellnamen, die es schon in der 4-Feld-Zeit gab
                     (Gluon v2014.1 bis v2017.1.x, Array ALT_MODELLE im
                     Skript), dazu wie Gluon 2018.1-2020.2:
                       <modell> <version> <sha256> <datei>   (2016.2.4-2017.1)
                       <modell> <version> <sha512> <datei>   (bis 2016.2)
                     Ausnahme CPE210/220/510/520 v1: deren 2016.2-sysupgrade
                     lehnt ath79-Images ab und der Knoten bleibt offline.
                   - alte Namen aus ALIAS_ALT (und -a), deren neuer Name in
                     der Basis steht, bekommen deren Image (vor dem Zusatz);
                     sonst, wenn weder Basis noch Zusatz sie fuehren, das
                     Image des neuen Namens aus dem Zusatz. Je nach Zeit
                     mit allen drei Zeilenformaten.
                   - x86 (generic, legacy, 64): siehe X86-ALTKNOTEN
                   - "---" ohne Unterschriften
                   Fuer jede Datei mit 4-Feld-Zeilen wird die sha256 gegen die
                   Datei geprueft und die sha512 aus der Datei berechnet.
    factory/, other/  Symlinks auf alle Dateien der Basis, dazu die Dateien
                 des Zusatzes, die zu einem ergaenzten Modell gehoeren
                 (Dateiname "...-<version>-<modell>.xxx" bzw. "-<modell>-xxx",
                 laengster passender Modellname gewinnt).
    andere Ordner (site/ usw.) und Dateien: Symlink auf die Basis, sonst auf
                 den Zusatz.
  Symlinks sind relativ und zeigen auf den Pfad in der Quelle (auch wenn der
  dort selbst ein Symlink ist). Die Quellverzeichnisse werden nur gelesen.

DANACH
  Die neuen Manifeste tragen KEINE Unterschrift. Vorher pruefen mit
  manifest-pruefen.sh <ausgabe>, dann neu unterschreiben (ecdsasign bzw. Gluons
  contrib/sign.sh), auch mit Schluesseln, die nur noch alte Firmware kennt.

X86-ALTKNOTEN
  x86 vor Gluon 2016.2.6 scheitert auf jeden Fall: Die Bootpartition wuchs
  mit LEDE 17.01 von 4 auf 16 MB, und erst 2016.2.6 hat das gestufte
  sysupgrade, das damit umgehen kann (Gluon #1010). Gluon bis 2021.1 verliert
  ausserdem auf dem EFI-Image (ab Gluon 2023.2, Bootpartition FAT) die
  Konfiguration (Gluon #2967). Deshalb fuer x86 (generic, legacy, 64;
  x86-geode gibt es erst ab 2017.1 und bleibt normal):
    - keine sha512-4-Feld-Zeile (die lesen nur Knoten bis 2016.2.3);
    - die sha256-4-Feld-Zeile (2016.2.4 bis 2017.1) zeigt auf das MBR-Image
      "...-<target>-mbr-sysupgrade.img.gz" aus <basis>/<domain>/other/
      (MBR, Bootpartition ext4; Neanderfunk baut es seit
      gluon-patches-hardware a50d4b3), fuer x86-generic auf das
      x86-legacy-MBR-Image, wenn die Basis eines hat ("generic" war bis 2016.2
      i486-Klasse). 2016.2.6+ und 2017.1 behalten die Konfiguration,
      2016.2.4/2016.2.5 nicht (dafuer Zwischenschritt 2016.2.6+, siehe Doku).
      Fehlt das MBR-Image, gibt es fuer x86 gar keine 4-Feld-Zeile (Warnung);
      die Knoten bleiben dann auf ihrer Firmware.
    -x alle: zusaetzlich die 5-Feld-Zeilen (ab 2018.1) aufs MBR-Image. Nur fuer
      ein Verzeichnis, das allein alte Knoten lesen (eigene Mirror-URL oder
      eigener Zweig): ein UEFI-only-Rechner bootet kein MBR. Fehlt das
      MBR-Image, bricht das Skript ab.
    -x aus: keine Umlenkung; x86 bekommt dann gar keine 4-Feld-Zeilen.
  Mit dem naechsten Release wechselt ein MBR-Knoten von selbst aufs EFI-Image.
  Sprungmatrix: docs/x86-altknoten.md

MULTIDOMAIN-BASIS (-D)
  Eine Multidomain-Firmware hat EIN Image fuer alle Domains, die Ausgabe ist
  flach (<basis>/{sysupgrade,factory,other,site}), die Knoten suchen ihr
  Update aber weiter unter <branch>/<domain>/sysupgrade. Mit -D wird die
  flache Basis zur Basis JEDES Domain-Ordners:
    -D auto    Domains aus <basis>/site/domains/*.conf (legt Gluons Bau so ab)
    -D datei   ein Domain-Code je Zeile, "#" als Kommentar
  Dazu kommt jeder Domain-Ordner, den ein Zusatz hat (alte Pfade, die nicht
  mehr in der Liste stehen, bekommen so trotzdem das neue Image; das Skript
  nennt sie). Die Zusaetze bleiben je Domain abgelegt.
  -k dir     flache Ausgabe der Key-Variante (Images mit SSH-Schluesseln). Damit
             gibt es zu jeder Domain auch "<domain>.key" mit dieser Basis;
             "<domain>-key" eines Zusatzes zaehlt als "<domain>.key". Ohne -k
             entstehen keine Key-Ordner, und ein Zusatz mit Key-Ordnern ist ein
             Fehler.
  Beispiel (Multidomain-stable, ERX-Zwischenbau, Sackgasse):
    manifeste-zusammenfuehren.sh -n -D auto \
        -b images-<lauf>/multidomain/ffnef-multi \
        -k images-<lauf>/multidomain/ffnef-multi-key \
        -z stable.2023.2.6-26101600sta -z sackgasse.2021.1.2-24112319 \
        -o stable.<version>-erx-sackgasse

ZUSATZ OHNE KEY-ORDNER
  Hat ein Zusatz zu einem Key-Ordner nur den normalen Domain-Ordner (z. B. ein
  Zwischenbau, den es nur ohne SSH-Schluessel gibt), kommen dessen
  sysupgrade-Images auch in den Key-Ordner. Ein Upgrade behaelt die Schluessel
  des Knotens; mit "sysupgrade -n" sind sie weg. factory/ und other/ kommen
  deshalb nicht mit. Das Skript nennt am Ende, wie viele Key-Ordner das sind.

GRENZEN
  - Ob die Basis-Firmware den Sprung von einem alten Stand aushaelt (Migration
    der Konfiguration), prueft das Skript nicht; das Manifest macht ihn nur
    moeglich. Alte Gluon-Versionen haben keine Versionssperre; was eine
    neuere Version an Konfiguration nicht mehr migriert, muss ein eigenes
    Skript in deren Image erledigen.
  - Alte Namen ohne Image (weder in den Manifesten noch per Alias) zaehlt das
    Skript am Ende auf; fuer sie hilft nur eine Zuordnung per -a.
  - Alte Lua-Autoupdater (bis 2016.2) pruefen BRANCH= gegen ihren Zweig:
    Das Manifest wirkt fuer sie nur, wenn <branch> ihr Zweig ist.

AUFRUF
  manifeste-zusammenfuehren.sh [optionen] -b <basis> -z <zusatz> [-z <zusatz> ...] -o <ausgabe>
  manifeste-zusammenfuehren.sh [optionen] -D auto -b <multi> [-k <multi-key>] [-z <zusatz> ...] -o <ausgabe>

  -b dir     Basis, z. B. /var/www/firmware/stable-v2023.2; mit -D flach
  -z dir     Zusatz, z. B. /var/www/firmware/eol-v2021.1. Mehrfach erlaubt,
             siehe MEHRERE ZUSAETZE.
  -o dir     Ausgabe, darf noch nicht existieren
  -B name    Zweig des neuen Manifests (Vorgabe: stable)
  -m datei   Manifest-Name in der Basis (Vorgabe: <branch>.manifest)
  -M datei   Manifest-Name in den Zusaetzen, fuer alle gleich (Vorgabe: je
             Zusatz das einzige *.manifest im sysupgrade-Ordner der Domain,
             sonst <branch>.manifest)
  -g dir     Abdeckung pruefen gegen einen Gluon-Quellbaum (Version des
             Zusatzes, z. B. ein Checkout von v2021.1.x): Am Ende stehen die
             Geraete aus dessen targets/, die im Ergebnis kein Image haben,
             je Target. Zeigt, welche Targets fuer den Zusatz noch gebaut
             werden muessten. Liest nur targets/ (Lua-Format ab v2019.1).
  -D liste   flache Multidomain-Basis fuer alle Domains, siehe MULTIDOMAIN-BASIS
  -k dir     flache Key-Variante dazu (nur mit -D)
  -x modus   x86-Altknoten: alt (Vorgabe), alle oder aus, siehe X86-ALTKNOTEN
  -a datei   zusaetzliche Zuordnungen alter -> neuer Modellnamen, "alt neu"
             je Zeile, "#" als Kommentar. Die bekannten stehen schon im
             Skript (Array ALIAS_ALT), die Datei kommt nur dazu.
  -A         keine Alias-Zeilen ergaenzen. Nur noch noetig, wenn die Basis
             selbst schon eine Ausgabe dieses Skripts ist, siehe MEHRERE
             ZUSAETZE.
  -d stunden DATE der neuen Manifeste um so viele Stunden zurueckdatieren
             (ganze Zahl, Vorgabe 0). Gluons Autoupdater laeuft einmal am Tag
             und dazu stuendlich mit --fallback; der stuendliche Lauf greift
             erst, wenn DATE aelter als PRIORITY + 1 Tage ist. Mit -d 24 (bei
             PRIORITY=0) laden die Knoten also binnen etwa einer Stunde, nachdem
             genug Unterschriften da sind, statt erst beim naechsten Tageslauf.
             DATE ist mit unterschrieben: nachtraeglich aendern geht nicht.
  -n         Probelauf: nur zaehlen und pruefen, nichts anlegen
  -h, --help diese Hilfe

BEISPIEL
  manifeste-zusammenfuehren.sh -n \
      -b /var/www/firmware/stable-v2023.2 \
      -z /var/www/firmware/eol-v2021.1 -M eol.manifest \
      -g ~/gluon-v2021.1.x \
      -o /var/www/firmware/stable-v2023.2+eol
  (dann ohne -n; den Symlink "stable" erst nach dem Unterschreiben umstellen)

MEHRERE ZUSAETZE
  -z mehrfach, in einem Aufruf:
    manifeste-zusammenfuehren.sh -b stable-basis -z zwischen -z eol -o stable-neu
  Rangfolge: Basis, dann die Zusaetze in der Reihenfolge der -z. Ein Modell
  kommt aus dem ersten Zusatz, der es fuehrt und das weder die Basis noch ein
  frueherer Zusatz schon deckt (auch nicht ueber einen Alias). Die
  Alias-Zeilen entstehen einmal am Ende ueber alle Zeilen, ohne Ketten. Die
  Symlinks zeigen direkt in die Quellen, ein Zwischenverzeichnis gibt es nicht.
  Frueher (bis gluon-manifest-tools a60ea0d) ging das nur in zwei Laeufen,
  die Ausgabe des ersten als Basis des zweiten, dort mit -A, sonst werden die
  Alias-Zeilen des ersten ihrerseits als Ziel eines Alias gelesen
  (x86-xen -> x86-xen_domu -> x86-generic). So gebaute Baeume brauchen ihr
  Zwischenverzeichnis weiter, die Symlinks zeigen hinein.

VORAUSSETZUNGEN
  bash, awk, GNU realpath (coreutils), sha256sum/sha512sum

EXIT-CODES
  0  fertig
  1  Pruefung fehlgeschlagen (Image fehlt, sha256 passt nicht, Link kaputt)
  2  falscher Aufruf
EOT
}

# Modellnamen der 4-Feld-Zeit: alle Namen aus GluonModel/GluonModelAlias
# (bis v2016.2.x) bzw. device/alias/manifest_alias/factory_image/
# sysupgrade_image (v2017.1.x) in targets/ aller Gluon-Tags v2014.1 bis
# v2017.1.8. Nur diese Namen melden Knoten, deren Autoupdater 4-Feld-Zeilen
# liest. Ermittelt am 05.10.2026 aus freifunk-gluon/gluon; aendert sich nicht
# mehr. Je Eintrag: Name, erster Tag, Target(s).
declare -ra ALT_MODELLE=(
	"8devices-carambola2-board v2016.1.4 ar71xx-generic"
	"a5-v11 v2017.1.1 ramips-rt305x"
	"alfa-ap121 v2016.1.3 ar71xx-generic"
	"alfa-ap121u v2016.1.3 ar71xx-generic"
	"alfa-hornet-ub v2016.1.3 ar71xx-generic"
	"alfa-network-ap121 v2016.2 ar71xx-generic"
	"alfa-network-ap121u v2016.2 ar71xx-generic"
	"alfa-network-hornet-ub v2016.2 ar71xx-generic"
	"alfa-network-n2-n5 v2016.2 ar71xx-generic"
	"alfa-network-tube2h v2016.2 ar71xx-generic"
	"allnet-all0315n v2015.1 ar71xx-generic"
	"buffalo-whr-hp-g300n v2016.1 ar71xx-generic"
	"buffalo-wzr-600dhp v2016.1 ar71xx-generic"
	"buffalo-wzr-hp-ag300h v2016.1 ar71xx-generic"
	"buffalo-wzr-hp-ag300h-wzr-600dhp v2014.4 ar71xx-generic"
	"buffalo-wzr-hp-g300nh v2016.1 ar71xx-generic"
	"buffalo-wzr-hp-g300nh2 v2016.2 ar71xx-generic"
	"buffalo-wzr-hp-g450h v2014.4 ar71xx-generic"
	"d-link-dir-505-rev-a1 v2016.1 ar71xx-generic"
	"d-link-dir-505-rev-a2 v2016.2 ar71xx-generic"
	"d-link-dir-615-rev-c1 v2015.1 ar71xx-generic,ar71xx-tiny"
	"d-link-dir-615-rev-e1 v2014.2 ar71xx-generic"
	"d-link-dir-825-rev-b1 v2014.2 ar71xx-generic"
	"d-link-dir-860l-b1 v2016.2 ramips-mt7621"
	"gl-ar150 v2016.2 ar71xx-generic"
	"gl-ar300m v2017.1.4 ar71xx-generic"
	"gl-ar750 v2017.1.8 ar71xx-generic"
	"gl-inet-6408a-v1 v2015.1 ar71xx-generic"
	"gl-inet-6416a-v1 v2015.1 ar71xx-generic"
	"lamobo-r1 v2017.1 sunxi"
	"lemaker-banana-pi v2016.1 sunxi"
	"lemaker-banana-pro v2016.2 sunxi"
	"lemaker-lamobo-r1 v2016.2 sunxi"
	"linksys-wrt1200ac v2017.1 mvebu"
	"linksys-wrt160nl v2014.3 ar71xx-generic"
	"meraki-mr12 v2016.1.4 ar71xx-generic"
	"meraki-mr16 v2016.1.4 ar71xx-generic"
	"meraki-mr62 v2016.1.4 ar71xx-generic"
	"meraki-mr66 v2016.1.4 ar71xx-generic"
	"mikrotik v2016.2 ar71xx-mikrotik"
	"mikrotik-nand-64m v2017.1 ar71xx-mikrotik"
	"mikrotik-nand-large v2017.1 ar71xx-mikrotik"
	"netgear-wndr3700 v2015.1 ar71xx-generic"
	"netgear-wndr3700v2 v2015.1 ar71xx-generic"
	"netgear-wndr3700v4 v2015.1 ar71xx-nand"
	"netgear-wndr3800 v2015.1 ar71xx-generic"
	"netgear-wndr4300 v2015.1 ar71xx-nand"
	"netgear-wndrmac v2015.1 ar71xx-generic"
	"netgear-wndrmacv2 v2015.1 ar71xx-generic"
	"netgear-wnr2200 v2016.2 ar71xx-generic"
	"onion-omega v2016.1.1 ar71xx-generic"
	"openmesh-mr1750 v2016.2 ar71xx-generic"
	"openmesh-mr1750v2 v2016.2 ar71xx-generic"
	"openmesh-mr600 v2016.1.5 ar71xx-generic"
	"openmesh-mr600v2 v2016.1.5 ar71xx-generic"
	"openmesh-mr900 v2016.1.5 ar71xx-generic"
	"openmesh-mr900v2 v2016.1.5 ar71xx-generic"
	"openmesh-om2p v2016.1.5 ar71xx-generic"
	"openmesh-om2p-hs v2016.1.5 ar71xx-generic"
	"openmesh-om2p-hsv2 v2016.1.5 ar71xx-generic"
	"openmesh-om2p-hsv3 v2016.2 ar71xx-generic"
	"openmesh-om2p-lc v2016.1.5 ar71xx-generic"
	"openmesh-om2pv2 v2016.1.5 ar71xx-generic"
	"openmesh-om5p v2016.1.5 ar71xx-generic"
	"openmesh-om5p-ac v2016.2 ar71xx-generic"
	"openmesh-om5p-acv2 v2016.2 ar71xx-generic"
	"openmesh-om5p-an v2016.1.5 ar71xx-generic"
	"raspberry-pi v2016.1 brcm2708-bcm2708"
	"raspberry-pi-2 v2016.1 brcm2708-bcm2709"
	"tp-link-archer-c25-v1 v2017.1.4 ar71xx-generic"
	"tp-link-archer-c2600 v2017.1 ipq806x"
	"tp-link-archer-c5-v1 v2015.1 ar71xx-generic"
	"tp-link-archer-c7-v2 v2014.4 ar71xx-generic"
	"tp-link-archer-c7-v4 v2017.1.8 ar71xx-generic"
	"tp-link-cpe210-v1.0 v2014.4 ar71xx-generic"
	"tp-link-cpe210-v1.1 v2016.1 ar71xx-generic"
	"tp-link-cpe220-v1.0 v2014.4 ar71xx-generic"
	"tp-link-cpe220-v1.1 v2016.1 ar71xx-generic"
	"tp-link-cpe510-v1.0 v2014.4 ar71xx-generic"
	"tp-link-cpe510-v1.1 v2016.1 ar71xx-generic"
	"tp-link-cpe520-v1.0 v2014.4 ar71xx-generic"
	"tp-link-cpe520-v1.1 v2016.1 ar71xx-generic"
	"tp-link-re450 v2017.1 ar71xx-generic"
	"tp-link-tl-mr13u-v1 v2016.1.1 ar71xx-generic,ar71xx-tiny"
	"tp-link-tl-mr3020-v1 v2014.2 ar71xx-generic,ar71xx-tiny"
	"tp-link-tl-mr3040-v1 v2014.2 ar71xx-generic,ar71xx-tiny"
	"tp-link-tl-mr3040-v2 v2014.4 ar71xx-generic,ar71xx-tiny"
	"tp-link-tl-mr3220-v1 v2014.2 ar71xx-generic,ar71xx-tiny"
	"tp-link-tl-mr3220-v2 v2015.1 ar71xx-generic,ar71xx-tiny"
	"tp-link-tl-mr3420-v1 v2014.2 ar71xx-generic,ar71xx-tiny"
	"tp-link-tl-mr3420-v2 v2014.2 ar71xx-generic,ar71xx-tiny"
	"tp-link-tl-wa701n-nd-v1 v2015.1 ar71xx-generic,ar71xx-tiny"
	"tp-link-tl-wa701n-nd-v2 v2015.1 ar71xx-generic,ar71xx-tiny"
	"tp-link-tl-wa7210n-v2 v2017.1 ar71xx-tiny"
	"tp-link-tl-wa730re-v1 v2017.1 ar71xx-tiny"
	"tp-link-tl-wa750re-v1 v2014.4 ar71xx-generic,ar71xx-tiny"
	"tp-link-tl-wa7510n-v1 v2016.1.3 ar71xx-generic,ar71xx-tiny"
	"tp-link-tl-wa801n-nd-v1 v2015.1.2 ar71xx-generic,ar71xx-tiny"
	"tp-link-tl-wa801n-nd-v2 v2014.4 ar71xx-generic,ar71xx-tiny"
	"tp-link-tl-wa801n-nd-v3 v2016.2 ar71xx-generic,ar71xx-tiny"
	"tp-link-tl-wa830re-v1 v2015.1.1 ar71xx-generic,ar71xx-tiny"
	"tp-link-tl-wa830re-v2 v2015.1 ar71xx-generic,ar71xx-tiny"
	"tp-link-tl-wa850re-v1 v2014.4 ar71xx-generic,ar71xx-tiny"
	"tp-link-tl-wa860re-v1 v2015.1 ar71xx-generic,ar71xx-tiny"
	"tp-link-tl-wa901n-nd-v1 v2016.1 ar71xx-generic,ar71xx-tiny"
	"tp-link-tl-wa901n-nd-v2 v2014.2 ar71xx-generic,ar71xx-tiny"
	"tp-link-tl-wa901n-nd-v3 v2015.1 ar71xx-generic,ar71xx-tiny"
	"tp-link-tl-wa901n-nd-v4 v2016.2 ar71xx-generic,ar71xx-tiny"
	"tp-link-tl-wdr3500-v1 v2014.2 ar71xx-generic"
	"tp-link-tl-wdr3600-v1 v2014.2 ar71xx-generic"
	"tp-link-tl-wdr4300-v1 v2014.2 ar71xx-generic"
	"tp-link-tl-wdr4900-v1 v2014.4 mpc85xx-generic"
	"tp-link-tl-wr1043n-nd-v1 v2014.2 ar71xx-generic"
	"tp-link-tl-wr1043n-nd-v2 v2014.4 ar71xx-generic"
	"tp-link-tl-wr1043n-nd-v3 v2016.1 ar71xx-generic"
	"tp-link-tl-wr1043n-nd-v4 v2016.2.3 ar71xx-generic"
	"tp-link-tl-wr1043n-v5 v2017.1.5 ar71xx-generic"
	"tp-link-tl-wr2543n-nd-v1 v2015.1 ar71xx-generic"
	"tp-link-tl-wr703n-v1 v2014.4 ar71xx-generic,ar71xx-tiny"
	"tp-link-tl-wr710n-v1 v2014.4 ar71xx-generic"
	"tp-link-tl-wr710n-v2 v2016.1 ar71xx-generic,ar71xx-tiny"
	"tp-link-tl-wr710n-v2.1 v2016.2 ar71xx-generic"
	"tp-link-tl-wr740n-nd-v1 v2014.2 ar71xx-generic,ar71xx-tiny"
	"tp-link-tl-wr740n-nd-v3 v2014.2 ar71xx-generic,ar71xx-tiny"
	"tp-link-tl-wr740n-nd-v4 v2014.2 ar71xx-generic,ar71xx-tiny"
	"tp-link-tl-wr740n-nd-v5 v2015.1.2 ar71xx-generic,ar71xx-tiny"
	"tp-link-tl-wr741n-nd-v1 v2014.2 ar71xx-generic,ar71xx-tiny"
	"tp-link-tl-wr741n-nd-v2 v2014.2 ar71xx-generic,ar71xx-tiny"
	"tp-link-tl-wr741n-nd-v4 v2014.2 ar71xx-generic,ar71xx-tiny"
	"tp-link-tl-wr741n-nd-v5 v2015.1.2 ar71xx-generic,ar71xx-tiny"
	"tp-link-tl-wr743n-nd-v1 v2015.1 ar71xx-generic,ar71xx-tiny"
	"tp-link-tl-wr743n-nd-v2 v2015.1 ar71xx-generic,ar71xx-tiny"
	"tp-link-tl-wr841n-nd-v10 v2016.1 ar71xx-generic,ar71xx-tiny"
	"tp-link-tl-wr841n-nd-v11 v2016.1.5 ar71xx-generic,ar71xx-tiny"
	"tp-link-tl-wr841n-nd-v12 v2016.2.6 ar71xx-generic,ar71xx-tiny"
	"tp-link-tl-wr841n-nd-v3 v2014.2 ar71xx-generic,ar71xx-tiny"
	"tp-link-tl-wr841n-nd-v5 v2014.2 ar71xx-generic,ar71xx-tiny"
	"tp-link-tl-wr841n-nd-v7 v2014.2 ar71xx-generic,ar71xx-tiny"
	"tp-link-tl-wr841n-nd-v8 v2014.2 ar71xx-generic,ar71xx-tiny"
	"tp-link-tl-wr841n-nd-v9 v2014.2 ar71xx-generic,ar71xx-tiny"
	"tp-link-tl-wr842n-nd-v1 v2014.2 ar71xx-generic"
	"tp-link-tl-wr842n-nd-v2 v2014.2 ar71xx-generic"
	"tp-link-tl-wr842n-nd-v3 v2016.2 ar71xx-generic"
	"tp-link-tl-wr843n-nd-v1 v2016.1 ar71xx-generic,ar71xx-tiny"
	"tp-link-tl-wr940n-nd-v1 v2016.1 ar71xx-generic"
	"tp-link-tl-wr940n-nd-v2 v2016.1 ar71xx-generic"
	"tp-link-tl-wr940n-nd-v3 v2016.1 ar71xx-generic"
	"tp-link-tl-wr940n-v1 v2017.1 ar71xx-tiny"
	"tp-link-tl-wr940n-v2 v2017.1 ar71xx-tiny"
	"tp-link-tl-wr940n-v3 v2017.1 ar71xx-tiny"
	"tp-link-tl-wr940n-v4 v2016.2.3 ar71xx-generic,ar71xx-tiny"
	"tp-link-tl-wr940n-v5 v2017.1.8 ar71xx-tiny"
	"tp-link-tl-wr940n-v6 v2017.1.8 ar71xx-tiny"
	"tp-link-tl-wr941n-nd-v2 v2014.2 ar71xx-generic,ar71xx-tiny"
	"tp-link-tl-wr941n-nd-v3 v2014.2 ar71xx-generic,ar71xx-tiny"
	"tp-link-tl-wr941n-nd-v4 v2014.2 ar71xx-generic,ar71xx-tiny"
	"tp-link-tl-wr941n-nd-v5 v2015.1 ar71xx-generic,ar71xx-tiny"
	"tp-link-tl-wr941n-nd-v6 v2015.1 ar71xx-generic,ar71xx-tiny"
	"tp-link-wbs210-v1.20 v2017.1 ar71xx-generic"
	"tp-link-wbs510-v1.20 v2017.1 ar71xx-generic"
	"ubiquiti-airgateway v2016.1 ar71xx-generic"
	"ubiquiti-airgateway-lr v2017.1 ar71xx-generic"
	"ubiquiti-airgateway-pro v2017.1 ar71xx-generic"
	"ubiquiti-airrouter v2016.1 ar71xx-generic"
	"ubiquiti-bullet-m v2014.2 ar71xx-generic"
	"ubiquiti-bullet-m2 v2016.2 ar71xx-generic"
	"ubiquiti-bullet-m5 v2016.2 ar71xx-generic"
	"ubiquiti-loco-m v2015.1.2 ar71xx-generic"
	"ubiquiti-loco-m-xw v2014.4 ar71xx-generic"
	"ubiquiti-ls-sr71 v2015.1 ar71xx-generic"
	"ubiquiti-nanostation-loco-m2 v2016.2 ar71xx-generic"
	"ubiquiti-nanostation-loco-m2-xw v2017.1 ar71xx-generic"
	"ubiquiti-nanostation-loco-m5 v2016.2 ar71xx-generic"
	"ubiquiti-nanostation-loco-m5-xw v2017.1 ar71xx-generic"
	"ubiquiti-nanostation-m v2014.2 ar71xx-generic"
	"ubiquiti-nanostation-m-xw v2014.4 ar71xx-generic"
	"ubiquiti-nanostation-m2 v2016.2 ar71xx-generic"
	"ubiquiti-nanostation-m2-xw v2017.1 ar71xx-generic"
	"ubiquiti-nanostation-m5 v2016.2 ar71xx-generic"
	"ubiquiti-nanostation-m5-xw v2017.1 ar71xx-generic"
	"ubiquiti-picostation-m v2015.1.2 ar71xx-generic"
	"ubiquiti-picostation-m2 v2016.2 ar71xx-generic"
	"ubiquiti-rocket-m v2015.1.2 ar71xx-generic"
	"ubiquiti-rocket-m-ti v2017.1 ar71xx-generic"
	"ubiquiti-rocket-m-xw v2016.1.5 ar71xx-generic"
	"ubiquiti-rocket-m2 v2016.2 ar71xx-generic"
	"ubiquiti-rocket-m2-ti v2017.1 ar71xx-generic"
	"ubiquiti-rocket-m2-xw v2017.1 ar71xx-generic"
	"ubiquiti-rocket-m5 v2016.2 ar71xx-generic"
	"ubiquiti-rocket-m5-ti v2017.1 ar71xx-generic"
	"ubiquiti-rocket-m5-xw v2017.1 ar71xx-generic"
	"ubiquiti-unifi v2014.2 ar71xx-generic"
	"ubiquiti-unifi-ac-lite v2016.2 ar71xx-generic"
	"ubiquiti-unifi-ac-mesh v2017.1.8 ar71xx-generic"
	"ubiquiti-unifi-ac-pro v2016.2 ar71xx-generic"
	"ubiquiti-unifi-ap v2017.1 ar71xx-generic"
	"ubiquiti-unifi-ap-lr v2017.1 ar71xx-generic"
	"ubiquiti-unifi-ap-pro v2014.4 ar71xx-generic"
	"ubiquiti-unifiap-outdoor v2014.2 ar71xx-generic"
	"ubiquiti-unifiap-outdoor+ v2015.1 ar71xx-generic"
	"ubnt-erx v2017.1 ramips-mt7621"
	"ubnt-erx-sfp v2017.1.5 ramips-mt7621"
	"vocore v2015.1 ramips-rt305x"
	"vocore-16 v2017.1 ramips-rt305x"
	"vocore-8 v2017.1 ramips-rt305x"
	"vocore2 v2017.1 ramips-mt7628"
	"wd-my-net-n600 v2016.1 ar71xx-generic"
	"wd-my-net-n750 v2016.1 ar71xx-generic"
	"x86-64 v2016.1 x86-64"
	"x86-64-virtualbox v2016.1 x86-64"
	"x86-64-vmware v2016.1 x86-64"
	"x86-generic v2015.1 x86-generic"
	"x86-geode v2017.1 x86-geode"
	"x86-kvm v2015.1 x86-generic,x86-kvm_guest"
	"x86-virtualbox v2015.1 x86-generic"
	"x86-vmware v2015.1 x86-generic"
	"x86-xen v2016.1 x86-xen_domu"
	"x86-xen_domu v2017.1.1 x86-generic"
	"zbt-wg3526 v2017.1.5 ramips-mt7621"
)

# Diese Namen bekommen nie 4-Feld-Zeilen: Das sysupgrade von OpenWrt 15.05
# (Gluon 2016.2) lehnt ath79-Images dieser Geraete ab (support-list an anderem
# Offset). Der Autoupdater hat das Netz dann schon gestoppt, der Knoten bleibt
# bis zum Stromreset offline.
declare -ra OHNE_4FELD=(
	"tp-link-cpe210-v1.0"
	"tp-link-cpe210-v1.1"
	"tp-link-cpe220-v1.0"
	"tp-link-cpe220-v1.1"
	"tp-link-cpe510-v1.0"
	"tp-link-cpe510-v1.1"
	"tp-link-cpe520-v1.0"
	"tp-link-cpe520-v1.1"
)

# Alte -> heutige Modellnamen ("alt neu"), Stand 05.10.2026, gleich wie in
# manifest-altformat.sh: manifest_aliases aus Gluon v2023.2.6 (in v2025.1 entfernt),
# Namen nur aus v2022.1/v2023.1 und die Namen der 4-Feld-Zeit, wie Gluon sie
# damals selbst zugeordnet hat. Abgeschlossen; Ergaenzungen per -a.
declare -ra ALIAS_ALT=(
	# Alte Gluon-Modellnamen -> heutige, aus den manifest_aliases von Gluon v2023.2.6
	# (targets/*, "upgrade from OpenWrt 19.07"; in v2025.1 entfernt, Gluon 4e2bf620).
	# Am Ende ergaenzt: Namen, die nur v2022.1/v2023.1 kannten.
	# Die alten Namen sind die der ar71xx-/ramips-Zeit, so wie sie auch Gluon
	# 2016.2 bis 2020.2 meldet (z. B. tp-link-tl-wr1043n-nd-v4). Format: alt neu
	"asus-rt-ac57u asus-rt-ac57u-v1"
	"buffalo-wzr-hp-g300nh buffalo-wzr-hp-g300nh-rtl8366s"
	"cudy-wr1300 cudy-wr1300-v1"
	"d-link-dir-505-rev-a1 d-link-dir-505"
	"d-link-dir-505-rev-a2 d-link-dir-505"
	"d-link-dir-825-rev-b1 d-link-dir825b1"
	"gl-inet-6416a-v1 gl.inet-6416"
	"gl.inet-gl-ar300m gl.inet-gl-ar300m-nor"
	"netgear-ex3700-ex3800 netgear-ex3700"
	"netgear-wndr3700v2 netgear-wndr3700-v2"
	"netgear-wndr3700v5 netgear-wndr3700-v5"
	"netgear-wndr3800chmychart netgear-wndr3800ch"
	"netgear-wnr2200 netgear-wnr2200-8m"
	"openmesh-mr1750 openmesh-mr1750-v1"
	"openmesh-mr1750v2 openmesh-mr1750-v2"
	"openmesh-mr600 openmesh-mr600-v1"
	"openmesh-mr600v2 openmesh-mr600-v2"
	"openmesh-mr900 openmesh-mr900-v1"
	"openmesh-mr900v2 openmesh-mr900-v2"
	"openmesh-om2p openmesh-om2p-v1"
	"openmesh-om2p-hs openmesh-om2p-hs-v1"
	"openmesh-om2p-hsv2 openmesh-om2p-hs-v2"
	"openmesh-om2p-hsv3 openmesh-om2p-hs-v3"
	"openmesh-om2p-hsv4 openmesh-om2p-hs-v4"
	"openmesh-om2pv2 openmesh-om2p-v2"
	"openmesh-om2pv4 openmesh-om2p-v4"
	"openmesh-om5p-ac openmesh-om5p-ac-v1"
	"openmesh-om5p-acv2 openmesh-om5p-ac-v2"
	"raspberry-pi-2-model-b-rev-1.1 raspberrypi-2-model-b"
	"raspberry-pi-3-model-b-plus-rev-1.3 raspberrypi-3-model-b"
	"raspberry-pi-3-model-b-rev-1.2 raspberrypi-3-model-b"
	"raspberry-pi-4-model-b-rev-1.1 raspberrypi-4-model-b"
	"raspberry-pi-4-model-b-rev-1.2 raspberrypi-4-model-b"
	"raspberry-pi-4-model-b-rev-1.4 raspberrypi-4-model-b"
	"raspberry-pi-4-model-b-rev-1.5 raspberrypi-4-model-b"
	"raspberry-pi-model-b-plus-rev-1.2 raspberrypi-model-b"
	"raspberry-pi-model-b-rev-1 raspberrypi-model-b"
	"raspberry-pi-model-b-rev-2 raspberrypi-model-b"
	"raspberrypi-3-model-b-plus raspberrypi-3-model-b"
	"raspberrypi-model-b-plus raspberrypi-model-b"
	"raspberrypi-model-b-rev2 raspberrypi-model-b"
	"tp-link-archer-c50 tp-link-archer-c50-v1"
	"tp-link-archer-c6-v2 tp-link-archer-c6-v2-eu-ru-jp"
	"tp-link-cpe210-v1.0 tp-link-cpe210-v1"
	"tp-link-cpe210-v1.1 tp-link-cpe210-v1"
	"tp-link-cpe210-v2.0 tp-link-cpe210-v2"
	"tp-link-cpe210-v3.0 tp-link-cpe210-v3"
	"tp-link-cpe210-v3.1 tp-link-cpe210-v3"
	"tp-link-cpe210-v3.20 tp-link-cpe210-v3"
	"tp-link-cpe510-v1.0 tp-link-cpe510-v1"
	"tp-link-cpe510-v1.1 tp-link-cpe510-v1"
	"tp-link-tl-wr1043n-nd-v2 tp-link-tl-wr1043nd-v2"
	"tp-link-tl-wr1043n-nd-v3 tp-link-tl-wr1043nd-v3"
	"tp-link-tl-wr1043n-nd-v4 tp-link-tl-wr1043nd-v4"
	"tp-link-tl-wr2543n-nd-v1 tp-link-tl-wr2543n-nd"
	"tp-link-tl-wr842n-nd-v3 tp-link-tl-wr842n-v3"
	"tp-link-wbs210-v1.20 tp-link-wbs210-v1"
	"tp-link-wbs510-v1.20 tp-link-wbs510-v1"
	"ubiquiti-unifi ubiquiti-unifi-ap"
	"ubiquiti-unifi-6-lr ubiquiti-unifi-6-lr-v1"
	"ubiquiti-unifiap-outdoor+ ubiquiti-unifi-ap-outdoor+"
	"ubnt-erx ubiquiti-edgerouter-x"
	"ubnt-erx-sfp ubiquiti-edgerouter-x-sfp"
	"x86-kvm x86-generic"
	"x86-xen_domu x86-generic"
	"zbt-wg3526 zbtlink-zbt-wg3526-16m"
	"zbt-wg3526-16m zbtlink-zbt-wg3526-16m"
	"zbt-wg3526-32m zbtlink-zbt-wg3526-32m"
	# Ergaenzt 04.10.2026: nur in v2022.1.4 und v2023.1.2, in v2023.2 schon entfernt
	"tp-link-re355 tp-link-re355-v1"
	"tp-link-re450 tp-link-re450-v1"
	# Bewusst NICHT (05.10.2026):
	# - netgear-wndr3700v4 -> netgear-wndr3700-v4: Upgrade-Pfad nie gegangen
	#   (Kernelpartition gewachsen), Gluon e1437781 / OpenWrt 0d28e5d6.
	# Ergaenzt 05.10.2026: Gluon hat keinen Alias, OpenWrt ath79 fuehrt den
	# ar71xx-Namen aber in SUPPORTED_DEVICES (sysupgrade nimmt das Image an):
	"d-link-dap-1330-rev-a1 d-link-dap-1330-a1"
	"netgear-wndrmacv2 netgear-wndrmac-v2"
	# Ubiquiti NanoStation XW (ar71xx -> ath79), ergaenzt 05.10.2026 (adorfer): Gluon hat
	# die Aliase mit dem AirMax-Ausbau (a0f5b4e9, Gefahr eines schreibgeschuetzten
	# Flash, betrifft die Erstinstallation aus AirOS) entfernt und beim Wiedereinbau
	# (37bbab91) nicht zurueckgeholt. Der Sprung Sackgasse -> 2023.1.5 ging aber per
	# handgemachtem Manifest an einer Station in RDV ohne Eingriff durch.
	# ubiquiti-nanostation-m-xw heisst in beiden gleich und braucht keinen Alias.
	# Rocket M XW nicht: ath79 baut dafuer kein Gluon-Image.
	"ubiquiti-loco-m-xw ubiquiti-nanostation-loco-m-xw"
	"ubiquiti-nanostation-loco-m2-xw ubiquiti-nanostation-loco-m-xw"
	"ubiquiti-nanostation-loco-m5-xw ubiquiti-nanostation-loco-m-xw"
	"ubiquiti-nanostation-m2-xw ubiquiti-nanostation-m-xw"
	"ubiquiti-nanostation-m5-xw ubiquiti-nanostation-m-xw"
	# Achtung fuer Manifeste, die Gluon-2016.2-Knoten lesen: tp-link-cpe210-v1.x und
	# tp-link-cpe510-v1.x NICHT aufnehmen. Das sysupgrade von OpenWrt 15.05 lehnt das
	# ath79-Image ab (support-list fehlt), nachdem der Autoupdater das Netz schon
	# gestoppt hat; der Knoten bleibt bis zum Stromreset offline.
	# Ergaenzt 05.10.2026: Namen der 4-Feld-Zeit (Gluon 2015.1-2017.1), die weder
	# 2023.2 noch die Sackgasse fuehren, abgebildet wie damals in Gluon selbst
	# (fuer manifeste-zusammenfuehren.sh / manifest-altformat.sh -a).
	# WR940N v1-v3 liefen bis 2016.2 als GluonModelAlias der WR941N/ND v4-v6:
	"tp-link-tl-wr940n-nd-v1 tp-link-tl-wr941n-nd-v4"
	"tp-link-tl-wr940n-nd-v2 tp-link-tl-wr941n-nd-v5"
	"tp-link-tl-wr940n-nd-v3 tp-link-tl-wr941n-nd-v6"
	# Gluon 2015.1: Loco M und PicoStation M (XM) bekamen das ubnt-bullet-m-Image:
	"ubiquiti-loco-m ubiquiti-bullet-m"
	"ubiquiti-picostation-m ubiquiti-bullet-m"
	# x86-Varianten: dasselbe combined-Image wie generic bzw. 64 (VDI/VMDK nur
	# als Factory-Format verschieden):
	"x86-virtualbox x86-generic"
	"x86-vmware x86-generic"
	"x86-64-virtualbox x86-64"
	"x86-64-vmware x86-64"
	# x86-xen (Ziel x86-xen_domu, bis Gluon 2016.2) hat KEINEN Weg: x86-xen_domu steht in
	# keinem heutigen Manifest, der Knoten meldet "No matching firmware found". Ein Alias
	# auf x86-generic waere ungetestet und bricht vermutlich (domU paravirtualisiert, heute
	# GRUB). Solche Knoten von Hand umstellen.
	"x86-xen x86-xen_domu"
)

falsch() { echo "$1" >&2; echo "Hilfe: $0 --help" >&2; exit 2; }

for arg in "$@"; do
	case "$arg" in --help|-h) hilfe; exit 0 ;; esac
done

BASIS=""; ZUSAETZE=(); AUS=""; BRANCH="stable"; MB=""; MZ=""; GLUON=""; PROBE=0
ALIASE=""; X86="alt"; KEIN_ALIAS=0; DLISTE=""; KBASIS=""; ZURUECK=0
while getopts "b:z:o:B:m:M:a:Ag:x:D:k:d:n" opt; do
	case "$opt" in
		b) BASIS="$OPTARG" ;;
		z) ZUSAETZE+=("$OPTARG") ;;
		o) AUS="$OPTARG" ;;
		B) BRANCH="$OPTARG" ;;
		m) MB="$OPTARG" ;;
		M) MZ="$OPTARG" ;;
		a) ALIASE="$OPTARG" ;;
		A) KEIN_ALIAS=1 ;;
		g) GLUON="$OPTARG" ;;
		x) X86="$OPTARG" ;;
		D) DLISTE="$OPTARG" ;;
		k) KBASIS="$OPTARG" ;;
		d) ZURUECK="$OPTARG" ;;
		n) PROBE=1 ;;
		*) falsch "Unbekannte Option." ;;
	esac
done
shift $((OPTIND - 1))
[ $# -eq 0 ] || falsch "Unerwartete Argumente: $*"
if [ -n "$DLISTE" ]; then
	[ -n "$BASIS" ] && [ -n "$AUS" ] || falsch "-b und -o sind Pflicht."
else
	[ -n "$BASIS" ] && [ "${#ZUSAETZE[@]}" -gt 0 ] && [ -n "$AUS" ] || falsch "-b, -z und -o sind Pflicht."
	[ -z "$KBASIS" ] || falsch "-k gibt es nur mit -D."
fi
[ -d "$BASIS" ] || falsch "$BASIS ist kein Verzeichnis."
if [ -n "$DLISTE" ]; then
	[ -d "$BASIS/sysupgrade" ] || falsch "-D braucht eine flache Basis: $BASIS/sysupgrade fehlt."
	[ -z "$KBASIS" ] || [ -d "$KBASIS/sysupgrade" ] || falsch "-k braucht eine flache Ausgabe: $KBASIS/sysupgrade fehlt."
	if [ "$DLISTE" = auto ]; then
		[ -d "$BASIS/site/domains" ] || falsch "-D auto: $BASIS/site/domains fehlt, Domain-Liste mit -D <datei> angeben."
	else
		[ -r "$DLISTE" ] || falsch "$DLISTE nicht lesbar."
	fi
fi
for z in "${ZUSAETZE[@]}"; do [ -d "$z" ] || falsch "$z ist kein Verzeichnis."; done
[ -e "$AUS" ] && falsch "$AUS existiert schon; bitte einen neuen Namen nehmen."
[ -n "$MB" ] || MB="$BRANCH.manifest"
case "$X86" in alt|alle|aus) ;; *) falsch "-x kennt nur alt, alle oder aus." ;; esac
[[ "$ZURUECK" =~ ^(0|[1-9][0-9]{0,3})$ ]] || falsch "-d braucht eine ganze Zahl Stunden (0 bis 9999)."
[ -z "$ALIASE" ] || [ -r "$ALIASE" ] || falsch "$ALIASE nicht lesbar."
[ -z "$GLUON" ] || [ -d "$GLUON/targets" ] || falsch "$GLUON hat kein targets/."
realpath -s --relative-to=/ / >/dev/null 2>&1 || falsch "GNU realpath fehlt."
BASIS="$(realpath -s "$BASIS")"
[ -z "$KBASIS" ] || KBASIS="$(realpath -s "$KBASIS")"
for i in "${!ZUSAETZE[@]}"; do ZUSAETZE[i]="$(realpath -s "${ZUSAETZE[i]}")"; done
NZ="${#ZUSAETZE[@]}"
AUS="$(realpath -sm "$AUS")"

TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
printf '%s\n' "${ALT_MODELLE[@]}" | awk '{ print $1 }' | sort -u > "$TMP/alt"
printf '%s\n' "${OHNE_4FELD[@]}" | sort -u > "$TMP/ohne4"
: > "$TMP/alias"
{ printf '%s\n' "${ALIAS_ALT[@]}"; [ -n "$ALIASE" ] && cat "$ALIASE"; } \
	| sed 's/#.*//' | awk 'NF >= 2 { print $1, $2 }' > "$TMP/alias"
[ "$KEIN_ALIAS" = 0 ] || : > "$TMP/alias"
: > "$TMP/unbedient"; : > "$TMP/bedient"
FEHLER=0
SUMME_B=0; SUMME_DOM=0; SUMME_Z=(); OHNEKEY_N=()
for i in "${!ZUSAETZE[@]}"; do SUMME_Z[i]=0; OHNEKEY_N[i]=0; done

# verlinken <quelle> <zielordner>: relativer Symlink im Zielordner
verlinken() {
	local q="$1" zo="$2"
	[ "$PROBE" = 1 ] && return 0
	mkdir -p "$zo" || exit 1
	ln -s "$(realpath -s --relative-to="$zo" "$q")" "$zo/$(basename "$q")" || exit 1
}

# kopf_wert <manifest> <schluessel>
kopf_wert() { sed '/^---$/,$d' "$1" | sed -n "s/^$2=//p" | head -n 1; }

# Modell zu einem Dateinamen: laengster Modellname aus <liste>, der hinter
# "-<version>-" steht und von "." oder "-" oder Ende gefolgt wird
modell_zu_datei() {
	awk -v f="$1" -v v="$2" '
		{ m[NR] = $1 }
		END {
			i = index(f, "-" v "-"); if (!i) exit
			rest = substr(f, i + length(v) + 2); best = ""
			for (k in m) {
				n = m[k]; l = length(n)
				if (substr(rest, 1, l) == n) {
					c = substr(rest, l + 1, 1)
					if ((c == "" || c == "." || c == "-") && l > length(best)) best = n
				}
			}
			if (best != "") print best
		}' "$3"
}

# Domain-Ordner: Vereinigung aus Basis und Zusatz. Flache Ablage (eine
# Domain, <wurzel>/sysupgrade/...) zaehlt als eine Domain ".".
flach=0; for z in "$BASIS" "${ZUSAETZE[@]}"; do [ -d "$z/sysupgrade" ] && flach=$((flach + 1)); done
if [ -n "$DLISTE" ]; then
	# Multidomain: jede Domain aus der Liste (mit -k auch "<domain>.key"),
	# dazu jeder Domain-Ordner eines Zusatzes, Key-Namen auf ".key" gebracht
	for z in "${ZUSAETZE[@]}"; do
		[ -d "$z/sysupgrade" ] && falsch "Mit -D muessen die Zusaetze Domain-Ordner haben, $z ist flach."
	done
	if [ "$DLISTE" = auto ]; then
		( cd "$BASIS/site/domains" && find . -maxdepth 1 -name '*.conf' -printf '%f\n' | sed 's/\.conf$//' )
	else
		sed 's/#.*//' "$DLISTE" | awk 'NF { print $1 }'
	fi | sort -u > "$TMP/liste"
	[ -s "$TMP/liste" ] || falsch "Die Domain-Liste ist leer."
	grep -v -E '^[0-9A-Za-z_]+$' "$TMP/liste" >&2 && falsch "Ungueltige Domain-Codes in der Liste (siehe oben)."
	{ cat "$TMP/liste"; [ -z "$KBASIS" ] || sed 's/$/.key/' "$TMP/liste"
	  for z in "${ZUSAETZE[@]}"; do ( cd "$z" && find . -mindepth 1 -maxdepth 1 -type d -printf '%f\n' ); done \
		| sed 's/-key$/.key/'; } | sort -u > "$TMP/domains"
	if [ -z "$KBASIS" ] && grep -q '\.key$' "$TMP/domains"; then
		falsch "Ein Zusatz hat Key-Ordner ($(grep -c '\.key$' "$TMP/domains")), dafuer fehlt -k mit der Key-Variante."
	fi
	{ cat "$TMP/liste"; sed 's/$/.key/' "$TMP/liste"; } | sort -u | comm -13 - "$TMP/domains" > "$TMP/extra"
	[ -s "$TMP/extra" ] && echo "Nicht in der Domain-Liste, nur aus den Zusaetzen (bekommen trotzdem die Basis): $(tr '\n' ' ' < "$TMP/extra")" >&2
	echo "Multidomain-Basis fuer $(wc -l < "$TMP/domains" | tr -d ' ') Domain-Ordner ($(wc -l < "$TMP/liste" | tr -d ' ') Domains$( [ -n "$KBASIS" ] && echo ', mit .key'))" >&2
elif [ "$flach" -gt 0 ]; then
	[ "$flach" = $((NZ + 1)) ] \
		|| falsch "Basis und Zusaetze muessen gleich abgelegt sein: alle flach (<wurzel>/sysupgrade) oder alle mit Domain-Ordnern."
	echo . > "$TMP/domains"
else
	# Key-Ordner heissen je nach Bau "<domain>.key" (2025.1) oder
	# "<domain>-key" (Sackgasse 2021.1). Ein Zusatz-Ordner zaehlt unter dem
	# Namen, den die Basis fuer ihn hat, sonst bekaemen die Key-Domains der
	# Basis keine Zusatz-Zeilen und daneben entstuende ein zweiter Ordner.
	{ ( cd "$BASIS" && find . -mindepth 1 -maxdepth 1 -type d -printf '%f\n' )
	  for z in "${ZUSAETZE[@]}"; do ( cd "$z" && find . -mindepth 1 -maxdepth 1 -type d -printf '%f\n' ); done | while IFS= read -r d; do
		case "$d" in
			*-key) [ -d "$BASIS/${d%-key}.key" ] && d="${d%-key}.key" ;;
			*.key) [ -d "$BASIS/${d%.key}-key" ] && d="${d%.key}-key" ;;
		esac
		printf '%s\n' "$d"
	  done; } | sort -u > "$TMP/domains"
fi

# Dateien direkt in der Basis-Wurzel (README u. a.) mitnehmen; bei -D ist die
# Wurzel der Basis schon ein Domain-Ordner, ihre Dateien kommen je Domain mit
if [ -z "$DLISTE" ]; then
	while IFS= read -r f; do
		verlinken "$BASIS/$f" "$AUS"
	done < <(cd "$BASIS" && find . -mindepth 1 -maxdepth 1 ! -type d -printf '%f\n' | sort)
fi

while IFS= read -r dom; do
	B="$BASIS/$dom"; O="$AUS/$dom"
	if [ -n "$DLISTE" ]; then
		case "$dom" in *.key) B="$KBASIS" ;; *) B="$BASIS" ;; esac
	fi
	# ZD[i]: Ordner dieser Domain im Zusatz i (Key-Namen wie oben gleichgesetzt)
	# OHNEKEY[i]=1: Key-Ordner, zu dem Zusatz i nur den normalen Ordner hat;
	# dann nur dessen sysupgrade (siehe ZUSATZ OHNE KEY-ORDNER)
	ZD=(); OHNEKEY=()
	for i in "${!ZUSAETZE[@]}"; do
		Z="${ZUSAETZE[i]}/$dom"
		if [ ! -d "$Z" ]; then
			case "$dom" in
				*.key) [ -d "${ZUSAETZE[i]}/${dom%.key}-key" ] && Z="${ZUSAETZE[i]}/${dom%.key}-key" ;;
				*-key) [ -d "${ZUSAETZE[i]}/${dom%-key}.key" ] && Z="${ZUSAETZE[i]}/${dom%-key}.key" ;;
			esac
		fi
		OHNEKEY[i]=0
		if [ ! -d "$Z" ]; then
			case "$dom" in
				*.key|*-key)
					nk="${dom%.key}"; nk="${nk%-key}"
					if [ -d "${ZUSAETZE[i]}/$nk/sysupgrade" ]; then
						Z="${ZUSAETZE[i]}/$nk"; OHNEKEY[i]=1; OHNEKEY_N[i]=$((OHNEKEY_N[i] + 1))
					fi ;;
			esac
		fi
		ZD[i]="$Z"
	done
	SUMME_DOM=$((SUMME_DOM + 1))
	MBF="$B/sysupgrade/$MB"

	# Modelle der Basis (5- und 4-Feld-Zeilen)
	: > "$TMP/b.modelle"
	if [ -f "$MBF" ]; then
		sed '/^---$/,$d' "$MBF" | awk 'NF == 4 || NF == 5 { print $1 }' | sort -u > "$TMP/b.modelle"
	elif [ -d "$B" ]; then
		echo "$dom: Basis ohne $MB, nur der Zusatz zaehlt." >&2
	fi

	# Zusatz-Zeilen fuer fehlende Modelle, Zusatz fuer Zusatz in der Reihenfolge
	# der -z: Ein Modell kommt aus dem ersten Zusatz, der es fuehrt und das
	# weder die Basis noch ein frueherer Zusatz schon hat.
	cp "$TMP/b.modelle" "$TMP/gedeckt"
	zinfo=""; z_irgendwas=0
	for i in "${!ZUSAETZE[@]}"; do
		Z="${ZD[i]}"
		if [ -n "$MZ" ]; then
			MZF="$Z/sysupgrade/$MZ"
		else
			# einziges *.manifest im Zusatz, sonst <branch>.manifest
			MZF="$(find "$Z/sysupgrade" -maxdepth 1 -name '*.manifest' 2>/dev/null)"
			[ "$(printf '%s' "$MZF" | grep -c .)" = 1 ] || MZF="$Z/sysupgrade/$BRANCH.manifest"
		fi
		: > "$TMP/z.zeilen.$i"; : > "$TMP/z.modelle.alle.$i"
		if [ -f "$MZF" ]; then
			sed '/^---$/,$d' "$MZF" | awk 'NF == 5' > "$TMP/z.alle"
			awk '{ print $1 }' "$TMP/z.alle" | sort -u > "$TMP/z.modelle.alle.$i"
			# Zusatz-Modell nur, wenn es noch nicht gedeckt ist, weder unter
			# diesem Namen noch ueber einen Alias (alt -> neu, neu gedeckt); im
			# zweiten Fall kommt spaeter die Alias-Zeile auf das vorhandene Image.
			# Namen aus OHNE_4FELD bekommen nie eine Alias-Zeile, sie bleiben
			# also beim Zusatz (sonst haetten sie gar kein Image).
			# (nicht NR == FNR: bei leerer Liste waere das auch fuer z.alle wahr)
			awk -v bf="$TMP/gedeckt" -v af="$TMP/alias" -v ohne="$TMP/ohne4" '
				BEGIN { while ((getline z < bf) > 0) b[z] = 1
				        while ((getline z < af) > 0) { split(z, a, " "); neu[a[1]] = a[2] }
				        while ((getline z < ohne) > 0) aus[z] = 1 }
				!($1 in b) && !(($1 in neu) && (neu[$1] in b) && !($1 in aus))' \
				"$TMP/z.alle" > "$TMP/z.zeilen.$i"
		fi
		awk '{ print $1 }' "$TMP/z.zeilen.$i" | sort -u > "$TMP/z.modelle.$i"
		cat "$TMP/z.modelle.$i" >> "$TMP/gedeckt"
		nz="$(wc -l < "$TMP/z.modelle.$i" | tr -d ' ')"
		SUMME_Z[i]=$((SUMME_Z[i] + nz))
		[ -s "$TMP/z.zeilen.$i" ] && z_irgendwas=1
		zinfo="$zinfo, aus Zusatz $((i + 1)) $nz"
	done
	nb="$(wc -l < "$TMP/b.modelle" | tr -d ' ')"
	SUMME_B=$((SUMME_B + nb))
	if [ "$NZ" = 1 ]; then
		echo "$dom: Basis $nb Modelle, aus dem Zusatz $nz dazu" >&2
	else
		echo "$dom: Basis $nb Modelle$zinfo dazu" >&2
	fi

	# Alle Zeilen mit Herkunft: "B|<i> modell version sha256 groesse datei",
	# <i> = Index des Zusatzes (0 = erstes -z)
	{ [ -f "$MBF" ] && sed '/^---$/,$d' "$MBF" | awk 'NF == 5 { print "B", $0 }'
	  for i in "${!ZUSAETZE[@]}"; do awk -v i="$i" '{ print i, $0 }' "$TMP/z.zeilen.$i"; done; } > "$TMP/zeilen"
	# alte Namen per Alias-Datei, die weder Basis noch Zusatz fuehren
	awk -v af="$TMP/alias" -v altf="$TMP/alt" -v ohne="$TMP/ohne4" '
		BEGIN { while ((getline z < altf) > 0) alt[z] = 1
		        while ((getline z < ohne) > 0) aus[z] = 1 }
		{ hat[$2] = 1; zeile[$2] = $0 }
		END {
			while ((getline z < af) > 0) {
				split(z, a, " ")
				# jeder bekannte alte Name; 4-Feld-Zeilen bekommt er unten nur,
				# wenn er aus der 4-Feld-Zeit stammt
				if (!(a[1] in aus) && !(a[1] in hat) && (a[2] in zeile) && !(a[1] in schon)) {
					split(zeile[a[2]], f, " ")
					print f[1], a[1], f[3], f[4], f[5], f[6]; schon[a[1]] = 1
				}
			}
		}' "$TMP/zeilen" > "$TMP/aliaszeilen"
	cat "$TMP/aliaszeilen" >> "$TMP/zeilen"
	na="$(wc -l < "$TMP/aliaszeilen" | tr -d ' ')"
	# Dateien, die 4-Feld-Zeilen brauchen
	awk -v altf="$TMP/alt" -v ohne="$TMP/ohne4" '
		BEGIN { while ((getline z < altf) > 0) alt[z] = 1
		        while ((getline z < ohne) > 0) aus[z] = 1 }
		($2 in alt) && !($2 in aus) { print $1, $4, $6 }' "$TMP/zeilen" | sort -u -k3,3 > "$TMP/vier"
	n4="$(awk '{ print $2 }' "$TMP/zeilen" | sort -u | awk -v altf="$TMP/alt" -v ohne="$TMP/ohne4" '
		BEGIN { while ((getline z < altf) > 0) alt[z] = 1; while ((getline z < ohne) > 0) aus[z] = 1 }
		($1 in alt) && !($1 in aus)' | wc -l | tr -d ' ')"
	echo "  davon $n4 Namen mit 4-Feld-Zeilen, $na alte Namen per Alias" >&2
	awk -v d="$dom" '{ print d, $2 }' "$TMP/zeilen" >> "$TMP/bedient"
	# alte Namen, fuer die es in dieser Domain kein Image gibt
	awk '{ print $2 }' "$TMP/zeilen" | sort -u | comm -23 "$TMP/alt" - | comm -23 - "$TMP/ohne4" >> "$TMP/unbedient"

	# sha256 pruefen und sha512 berechnen (je Datei einmal, "vier" ist eindeutig)
	: > "$TMP/sha512"
	while read -r q h256 f; do
		if [ "$q" = B ]; then d="$B/sysupgrade/$f"; else d="${ZD[q]}/sysupgrade/$f"; fi
		if [ ! -f "$d" ]; then
			echo "  fehlt: $d" >&2; FEHLER=1; continue
		fi
		ist="$(sha256sum "$d" | cut -d' ' -f1)"
		if [ "$ist" != "$h256" ]; then
			echo "  sha256 passt nicht: $f (Datei $ist, Manifest $h256)" >&2; FEHLER=1; continue
		fi
		echo "$f $(sha512sum "$d" | cut -d' ' -f1)" >> "$TMP/sha512"
	done < "$TMP/vier"

	# x86-Altknoten: Abbildung EFI-Image -> MBR-Image, siehe X86-ALTKNOTEN.
	# Je Zeile: <datei> <4feld-datei> <sha256> <sha512> <5feld-datei> <sha256> <groesse>
	: > "$TMP/mbr"
	if [ "$X86" != aus ]; then
		leg="$( [ -d "$B/other" ] && cd "$B/other" && find . -maxdepth 1 -name '*-x86-legacy-mbr-sysupgrade.img.gz' -printf '%f\n' | head -n 1)"
		while IFS= read -r f; do
			m="${f%-sysupgrade.img.gz}-mbr-sysupgrade.img.gz"
			if [ ! -f "$B/other/$m" ]; then
				if [ "$X86" = alle ]; then
					echo "  x86: other/$m fehlt (-x alle verlangt das MBR-Image)" >&2; FEHLER=1
				else
					echo "  x86: other/$m fehlt; fuer x86 keine 4-Feld-Zeilen, Altknoten bleiben stehen" >&2
				fi
				continue
			fi
			m4="$m"
			case "$f" in
				*-x86-generic-sysupgrade.img.gz)
					if [ -n "$leg" ]; then m4="$leg"
					else echo "  x86: kein x86-legacy-MBR-Image; Knoten bis 2016.2 ohne SSE2 bekaemen x86-generic (pentium4)" >&2; fi ;;
			esac
			echo "$f $m4 $(sha256sum "$B/other/$m4" | cut -d' ' -f1) $(sha512sum "$B/other/$m4" | cut -d' ' -f1)" \
				"$m $(sha256sum "$B/other/$m" | cut -d' ' -f1) $(stat -c %s "$B/other/$m")" >> "$TMP/mbr"
			for x in "$m4" "$m"; do
				[ "$PROBE" = 1 ] || [ -e "$O/sysupgrade/$x" ] || verlinken "$B/other/$x" "$O/sysupgrade"
			done
		done < <(awk '$1 == "B" { print $6 }' "$TMP/zeilen" | sort -u | grep -E -- '-x86-(generic|legacy|64)-sysupgrade\.img\.gz$')
		[ -s "$TMP/mbr" ] && echo "  x86: $(wc -l < "$TMP/mbr" | tr -d ' ') Image(s) auf MBR umgelenkt ($( [ "$X86" = alle ] && echo 'sha256-4-Feld- und 5-Feld-Zeilen' || echo 'nur sha256-4-Feld-Zeilen'); keine sha512-Zeilen fuer x86)" >&2
	fi

	# Unterordner: Vereinigung
	{ [ -d "$B" ] && ( cd "$B" && find . -mindepth 1 -maxdepth 1 -printf '%f\n' )
	  for i in "${!ZUSAETZE[@]}"; do
		Z="${ZD[i]}"; [ -d "$Z" ] || continue
		if [ "${OHNEKEY[i]}" = 1 ]; then echo sysupgrade
		else ( cd "$Z" && find . -mindepth 1 -maxdepth 1 -printf '%f\n' ); fi
	  done; } | sort -u > "$TMP/teile"
	while IFS= read -r t; do
		case "$t" in
			sysupgrade|factory|other)
				# Basis komplett (ohne Manifeste und Editor-Reste)
				if [ -d "$B/$t" ]; then
					while IFS= read -r f; do [ -e "$O/$t/$f" ] || [ -L "$O/$t/$f" ] || verlinken "$B/$t/$f" "$O/$t"
					done < <(cd "$B/$t" && find . -mindepth 1 -maxdepth 1 ! -type d -printf '%f\n' \
						| grep -v -e '\.manifest$' -e '\.manifest\.' -e '~$' | sort)
				fi
				for i in "${!ZUSAETZE[@]}"; do
					Z="${ZD[i]}"
					[ -d "$Z/$t" ] || continue
					[ "${OHNEKEY[i]}" = 0 ] || [ "$t" = sysupgrade ] || continue
					if [ "$t" = sysupgrade ]; then
						awk '{ print $5 }' "$TMP/z.zeilen.$i" | sort -u | while IFS= read -r f; do
							[ -e "$O/$t/$f" ] && { echo "  $t/$f gibt es schon" >&2; continue; }
							verlinken "$Z/$t/$f" "$O/$t"
						done
					else
						v="$(awk 'NR == 1 { print $2 }' "$TMP/z.zeilen.$i")"
						[ -n "$v" ] || continue
						while IFS= read -r f; do
							m="$(modell_zu_datei "$f" "$v" "$TMP/z.modelle.alle.$i")"
							[ -n "$m" ] && grep -qxF "$m" "$TMP/z.modelle.$i" || continue
							[ -e "$O/$t/$f" ] && { echo "  $t/$f gibt es schon" >&2; continue; }
							verlinken "$Z/$t/$f" "$O/$t"
						done < <(cd "$Z/$t" && find . -mindepth 1 -maxdepth 1 ! -type d -printf '%f\n' | sort)
					fi
				done
				;;
			*)
				if [ -e "$B/$t" ]; then verlinken "$B/$t" "$O"
				else
					for i in "${!ZUSAETZE[@]}"; do
						Z="${ZD[i]}"
						[ "${OHNEKEY[i]}" = 0 ] && [ -e "$Z/$t" ] && { verlinken "$Z/$t" "$O"; break; }
					done
				fi
				;;
		esac
	done < "$TMP/teile"

	# neues Manifest
	[ -f "$MBF" ] || [ "$z_irgendwas" = 1 ] || continue
	prio="$( [ -f "$MBF" ] && kopf_wert "$MBF" PRIORITY )"
	{
		echo "BRANCH=$BRANCH"
		echo "DATE=$(date -d "@$(( $(date +%s) - ZURUECK * 3600 ))" '+%Y-%m-%d %H:%M:%S%:z')"
		echo "PRIORITY=${prio:-0}"
		echo
		awk -v shafile="$TMP/sha512" -v altf="$TMP/alt" -v ohne="$TMP/ohne4" \
		    -v mbrf="$TMP/mbr" -v alle="$( [ "$X86" = alle ] && echo 1 || echo 0)" '
			BEGIN { while ((getline z < shafile) > 0) { split(z, a, " "); s512[a[1]] = a[2] }
			        while ((getline z < altf) > 0) alt[z] = 1
			        while ((getline z < ohne) > 0) aus[z] = 1
			        while ((getline z < mbrf) > 0) { split(z, a, " ")
			                m4[a[1]] = a[2]; m4s[a[1]] = a[3]; m4x[a[1]] = a[4]
			                m5[a[1]] = a[5]; m5s[a[1]] = a[6]; m5g[a[1]] = a[7] } }
			{
				if (alle && ($6 in m5)) print $2, $3, m5s[$6], m5g[$6], m5[$6]
				else print $2, $3, $4, $5, $6
				if (($2 in alt) && !($2 in aus)) {
					if ($6 ~ /-x86-(generic|legacy|64)-sysupgrade\.img\.gz$/) {
						# x86: nur sha256 aufs MBR-Image, keine sha512-Zeile (X86-ALTKNOTEN)
						if ($6 in m4) print $2, $3, m4s[$6], m4[$6]
					} else if ($6 in s512) {
						print $2, $3, $4, $6
						print $2, $3, s512[$6], $6
					}
				}
			}' "$TMP/zeilen"
		echo "---"
	} > "$TMP/manifest"
	if [ "$PROBE" = 0 ]; then
		mkdir -p "$O/sysupgrade" && cp "$TMP/manifest" "$O/sysupgrade/$BRANCH.manifest" || exit 1
		# jede Datei im Manifest muss als Link da sein und aufloesen
		awk 'NF == 4 { print $4 } NF == 5 { print $5 }' "$TMP/manifest" | sort -u | while IFS= read -r f; do
			[ -e "$O/sysupgrade/$f" ] || { echo "  kaputt oder fehlt: $O/sysupgrade/$f" >&2; echo x >> "$TMP/kaputt"; }
		done
	fi
done < "$TMP/domains"

[ -s "$TMP/kaputt" ] && FEHLER=1
if [ -s "$TMP/unbedient" ]; then
	echo "Alte Namen (4-Feld-Zeit) ohne Image in mindestens einer Domain:" >&2
	sort "$TMP/unbedient" | uniq -c | awk '{ printf "  %s (%d Domains)\n", $2, $1 }' >&2
fi
if [ "$NZ" = 1 ]; then
	echo "Domains: $SUMME_DOM, Modelle aus der Basis: $SUMME_B, aus dem Zusatz ergaenzt: ${SUMME_Z[0]}" >&2
else
	zs=""; for i in "${!ZUSAETZE[@]}"; do zs="$zs, aus Zusatz $((i + 1)) (${ZUSAETZE[i]##*/}): ${SUMME_Z[i]}"; done
	echo "Domains: $SUMME_DOM, Modelle aus der Basis: $SUMME_B$zs" >&2
fi

for i in "${!ZUSAETZE[@]}"; do
	[ "${OHNEKEY_N[i]}" = 0 ] \
		|| echo "Zusatz $((i + 1)) (${ZUSAETZE[i]##*/}) hat fuer ${OHNEKEY_N[i]} Key-Ordner keine Key-Variante: dort stehen seine normalen sysupgrade-Images (ohne SSH-Schluessel)." >&2
done

if [ -n "$GLUON" ]; then
	# Geraete aus targets/: Hauptname plus aliases/manifest_aliases, dazu
	# factory_image/sysupgrade_image-Namen (x86). Eine Zeile je Geraet:
	# "<target> <name> [alias ...]"
	for tf in "$GLUON"/targets/*; do
		case "$(basename "$tf")" in *.mk|*.inc|generic) continue ;; esac
		awk -v t="$(basename "$tf")" -v q="'" '
			BEGIN {
				re_kopf = "(device|factory_image|sysupgrade_image)[(]" q "[^" q "]+" q
				re_str = q "[^" q "]+" q
			}
			{ sub(/--.*/, ""); s = s $0 " " }
			END {
				while (match(s, re_kopf)) {
					kopf = substr(s, RSTART, RLENGTH); s = substr(s, RSTART + RLENGTH)
					n = kopf; sub(/^[a-z_]+[(]/, "", n); n = substr(n, 2, length(n) - 2)
					if (kopf !~ /^device/) { if (!(n in x86)) { x86[n] = 1; print t, n }; continue }
					tiefe = 1; j = 1
					while (tiefe > 0 && j <= length(s)) {
						c = substr(s, j, 1)
						if (c == "(") tiefe++; else if (c == ")") tiefe--
						j++
					}
					body = substr(s, 1, j); zeile = t " " n
					while (match(body, /aliases[ \t]*=[ \t]*[{][^}]*[}]/)) {
						l = substr(body, RSTART, RLENGTH); body = substr(body, RSTART + RLENGTH)
						while (match(l, re_str)) { zeile = zeile " " substr(l, RSTART + 1, RLENGTH - 2); l = substr(l, RSTART + RLENGTH) }
					}
					print zeile
				}
			}' "$tf"
	done > "$TMP/geraete"
	sort -u "$TMP/bedient" > "$TMP/bedient.s"
	ndom="$(awk '{ print $1 }' "$TMP/bedient.s" | sort -u | wc -l | tr -d ' ')"
	echo "Abdeckung gegen $GLUON ($(git -C "$GLUON" describe --tags 2>/dev/null || echo 'Version unbekannt'), $ndom Domains mit Manifest):" >&2
	awk -v bf="$TMP/bedient.s" -v nd="$ndom" '
		BEGIN { while ((getline z < bf) > 0) { split(z, a, " "); if (!((a[1] SUBSEP a[2]) in g)) { g[a[1] SUBSEP a[2]] = 1; dn[a[2]]++ } } }
		{
			best = 0; for (i = 2; i <= NF; i++) if (dn[$i] > best) best = dn[$i]
			n[$1]++
			if (best == 0) fehl[$1] = fehl[$1] " " $2
			else if (best < nd) teil[$1] = teil[$1] " " $2 "(" best "/" nd ")"
		}
		END {
			for (t in n) {
				if (!(t in fehl) && !(t in teil)) continue
				printf "%s\t0\t  %s (%d Geraete)\n", t, t, n[t]
				if (t in fehl) printf "%s\t1\t    ohne Image:%s\n", t, fehl[t]
				if (t in teil) printf "%s\t2\t    nur in manchen Domains:%s\n", t, teil[t]
			}
		}' "$TMP/geraete" | sort -t "$(printf '\t')" -k1,1 -k2,2n | cut -f3- >&2
	[ -s "$TMP/geraete" ] || echo "  (keine Geraete in $GLUON/targets gefunden)" >&2
fi
if [ "$FEHLER" != 0 ]; then
	echo "Es gab Fehler (siehe oben)." >&2
	exit 1
fi
if [ "$PROBE" = 1 ]; then
	echo "Probelauf, nichts angelegt." >&2
else
	echo "Fertig: $AUS. Manifeste sind unsigniert -> manifest-pruefen.sh, dann neu unterschreiben." >&2
fi
exit 0
