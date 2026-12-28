# Midnight Simple Unit Frames 8.0 · Vollständiger Änderungsbericht

**[7.10](https://github.com/Mapkov2/MidnightSimpleUnitFrames/releases/tag/classic-v7.10) → [8.0 vom 28. Dezember 2026](https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/0fb2928228d9fbbfd6af444db922acc9f4c31586)** · Core · Stand 09:54 Uhr MEZ · [Video-Leitfaden](VIDEO_8.0_DE.md)

In 8.0 beginnt der Umbau direkt am Frame. Wähle einen Teil in der Vorschau, probiere lange Namen oder volle Aurareihen aus und übernimm nur die Einstellungen, die du auch auf anderen Frames haben möchtest.

## Was zuerst auffällt

1. **Die Vorschau wird zum Editor.** Ein Klick auf Namen, Porträt, Aura oder Zauberzeit führt zur passenden Einstellung. Unter „Sample“ kannst du sieben schwierige Situationen nachstellen.
2. **Ein gemeinsamer Look mit Ausnahmen.** „All frames“ bündelt die Vorgaben in zehn Schritten. Der Vergleich am einzelnen Frame zeigt, was dort anders ist.
3. **Mehrere Elemente auf einmal bewegen.** Mit Umschalt-Klick verschiebst du Frames und Auren zusammen. Über die Elementliste findest du auch verdeckte Teile.
4. **Zauber finden und Schalter direkt bedienen.** Die Suche versteht Zaubernamen und IDs, zeigt den Pfad und lässt dich geeignete Optionen im Treffer umschalten.
5. **Mehr Information dort, wo du hinsiehst.** Eigene Ressourcen am Ziel, Ziele direkt an Partymitgliedern und eingehende Heilungen auf Gruppenbegleitern.
6. **Änderungen erst ansehen, dann übernehmen.** Layoutvorschau, einzeln kopierbare Einstellungen, Vorher/Nachher-Werte und Undo über das Schließen des Menüs hinweg.
7. **Nutzungsdaten sind standardmäßig aus.** Die anonyme Übermittlung an Wago setzt eine ausdrückliche Auswahl voraus.
8. **Seit Beta 9** sind unter anderem die weiche Zielmarkierung für Gruppen, Kampftooltips per Taste und Korrekturen am Übergang von der Arenavorbereitung ins Match hinzugekommen.

## So liest du die Liste

- Ausgangspunkt ist die stabile **7.10** vom 17. Dezember 2026, Commit [a9e411468](https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/a9e411468d19cd1f7393fee1cdddb26792e40511). Die Vorabversionen hießen 7.1 Beta. Die letzte veröffentlichte Vergleichsstufe ist [8.0.0 Beta 9](https://github.com/Mapkov2/MidnightSimpleUnitFrames/releases/tag/v8.0.0-beta9) vom 26. Dezember. Der folgende Entwicklungsstand hat noch dieselbe Versionsnummer.
- **540 redaktionelle Einträge in 24 Bereichen.** Zusammengehörige Änderungen stehen teils in einer Zeile. Die verlinkten Commit-Kürzel belegen den jeweiligen Eintrag. „Nach Beta 9“ bedeutet, dass die zugehörigen Commits erst nach dieser Version in den Entwicklungszweig gelangten. Bei gemischten Belegen steht „Bis und nach Beta 9“.
- **Korrektur** beschreibt das sichtbare Fehlerbild und das geänderte Verhalten. Einige Fehler entstanden erst in einer 8.0-Alpha oder -Beta. Die Liste ist weder eine Zahl eindeutig verschiedener Bugs noch eine Liste derzeit offener Fehler.
- Berücksichtigt sind Retail, Forever, Classic Era, TBC und Mists Classic im Rahmen der verfügbaren Funktionen. Suite steht nur dort, wo Core eine Anbindung bereitstellt. Eine ausschließlich in Suite umgesetzte Änderung gehört in deren eigenen Changelog.
- Die Auswertung beruht auf Git-Ständen, Quelltext, Menüregistern und Versionshinweisen. Es gab keinen Test im Spiel und keine FPS-Messung. Uncommittierte Arbeiten und reine Test-, Build- oder Veröffentlichungsänderungen zählen nicht als Spielerfunktionen.

## Schon in 7.10 enthalten

Die zehn eigenständigen Startvorlagen, animierte HP-Texturen, Zehnerteilungen und Lücken, der Bedrohungsvorsprung über 100 % auf unterstützten Clients, getrennte Buff- und Debuffdeckkraft, eigene GCD-Farbe, Castbar-Leuchten pro Frame, Stagger-Prozent und die grundsätzliche Unterstützung für Retail 12.2 stehen bereits in den [7.10-Versionshinweisen](https://github.com/Mapkov2/MidnightSimpleUnitFrames/blob/a9e411468d19cd1f7393fee1cdddb26792e40511/CHANGELOG.md). Neu sind die jeweils unten beschriebenen Erweiterungen. Auch die Hervorhebung des letzten Kanalisierungsticks gab es schon. In 8.0 kannst du seine Farbe wählen und unterstützte Kanäle akustisch verfolgen.

## Inhalt

1. [Einstieg, Dashboard und Vorlagen](#bereich-1)
2. [Frame-Editor und gemeinsame Einstellungen](#bereich-2)
3. [Suche und Navigation](#bereich-3)
4. [Fenster, Bedienung und Darstellung](#bereich-4)
5. [Vorschau, Auswahl und Testfälle](#bereich-5)
6. [Edit Mode, Anker und Bewegung](#bereich-6)
7. [Looks, Formen, Texturen und Farben](#bereich-7)
8. [Gesundheit, Schilde, Reichweite und Texte](#bereich-8)
9. [Namen, Porträts und Status](#bereich-9)
10. [Party, Raid, Priorität und Begleiter](#bereich-10)
11. [Auren, Filter und Zauberindikatoren](#bereich-11)
12. [Buff-Erinnerungen und Waffenverzauberungen](#bereich-12)
13. [Zauberleisten, Kanalisierung und GCD](#bereich-13)
14. [Unterbrechungen](#bereich-14)
15. [Klassenressourcen, Mana und Zusatzleisten](#bereich-15)
16. [Arena, Bosse und PvP](#bereich-16)
17. [Kopieren, Zurücksetzen und Verlauf](#bereich-17)
18. [Profile, Import, Varianten und Wiederherstellung](#bereich-18)
19. [Gameplay, Tooltips und andere Addons](#bereich-19)
20. [Classic, Forever, Swing-Timer und Controller](#bereich-20)
21. [Sprachen und letzte Details](#bereich-21)
22. [Befehle, Meldungen und Tastenkürzel](#bereich-22)
23. [Weitere Detailkorrekturen im Editor](#bereich-23)
24. [Weniger Arbeit bei häufigen Aktualisierungen](#bereich-24)

<a id="bereich-1"></a>
## 1. Einstieg, Dashboard und Vorlagen

### Bis Beta 9

- **Neu** · Bei der ersten Einrichtung und über das Dashboard kannst du Layouts direkt vergleichen. Die Vorschau wechselt mit der Auswahl, bevor du ein Profil übernimmst. · [6cec92b4b] · [63a864cf2]
- **Neu** · Du kannst vom aktuellen Profil ausgehen, eine Vorlage ansehen oder ein Community-Profil importieren. · [6cec92b4b]
- **Neu** · Mit Suite siehst du vor der Auswahl auch die angebotenen Module im gemeinsamen Layout. Quick setup und Full setup führen von derselben Vorschau aus weiter. · [6cec92b4b] · [63a864cf2]
- **Neu** · Im ausführlichen Setup lassen sich Spieler, Ziel, Ziel des Ziels, Begleiter, Fokus und Bosse einzeln auswählen. · [6cec92b4b]
- **Neu** · Zur Auswahl gehören auch Power, Klassenressource sowie die Zauberleisten für Spieler, Ziel, Fokus und Bosse. · [6cec92b4b]
- **Neu** · Party, Schlachtzug, mythischer Schlachtzug und der eigene Platz in der Party lassen sich vorab einstellen. · [6cec92b4b]
- **Geändert** · Neue und zurückgesetzte Profile nutzen den überarbeiteten Modern-Raid-UI-Look mit Klassenfarben und kontrastreichen Namen. Modern Dark bleibt als dunkle Alternative verfügbar. · [6cec92b4b] · [c98747e02]
- **Neu** · „Darker class colors“ stellt eine dunklere Klassenpalette bereit, ohne dass du jede Klasse einzeln umfärben musst. · [7e063d3ac]
- **Geändert** · Die zehn mitgelieferten Layouts wurden mit der Vorschau abgeglichen. Dazu gehören Modern Raid UI, MSUF Blizzard, Modern Dark, Wayfarer, Nexus, Centered UI, Steam Deck, Portrait Focused Glow, Cinematic und Yulu Style. · [c98747e02]
- **Geändert** · Die alte geführte Tour und das 7.x-Fenster mit Upgrade-Highlights entfallen. Die Ersteinrichtung bleibt erhalten. · [bc1fb7f6f] · [63a864cf2]
- **Geändert** · Über das Dashboard kopierst du den Link zu msuf.dev für geteilte Profile und Login-Skins. Der Knopf zeigt je nach Installation das Core- oder Suite-Logo. Wago bleibt über Einrichtung und Profile erreichbar. · [4c0525e5f] · [bf425dacf]
- **Geändert** · Das Dashboard baut die vollständigen Versionshinweise erst beim Öffnen auf. Ältere Einträge werden bei Bedarf geladen. · [eae69d82b] · [61000c7a0]
- **Korrektur** · Links aus Versionshinweisen öffnen auch Zeilen ohne eigenen gespeicherten Wert. Ältere Links führen wieder zur Einstellung. Nicht unterstützte Ziele erscheinen als Text. · [59434de0f] · [c468524ee] · [6e0cd64c9]
- **Korrektur** · Nach dem Abstecher zum Profilimport kommst du zurück zur Einrichtung. Quick Setup reicht die Frame-Auswahl an den Suite-Installer weiter. · [8ec45c908]
- **Korrektur** · Der gemeinsame Startton wird beim Übergang zur Einrichtung nur einmal abgespielt. · [915f1f98d]
- **Korrektur** · Die Frage nach dem Cooldown-Anker wartet, bis beide Einrichtungsfenster geschlossen sind. · [37b9b20ed]
- **Korrektur** · Quick Setup erkennt die gerade aktivierte Klassenleiste sofort als Anker. · [547c54327]

### Bis und nach Beta 9

- **Neu** · Einzel- und Gruppenframes können schon im letzten Einrichtungsschritt unterschiedliche Farbstile erhalten. Beide Farbfelder stehen nebeneinander. · [6cec92b4b] · [625ad90ca]

### Nach Beta 9

- **Korrektur** · Das offene Setup passt sich beim Vergrößern und Verkleinern des Menüs an. · [f8b334b8a]
- **Korrektur** · Beim Verlassen der eigenen UI-Skalierung zeigt das Setup den tatsächlich wirksamen Maßstab. · [49e7d8900]
- **Korrektur** · Der Wechsel zwischen Installer-Vorschauen bleibt vom Schließen bei Kampfbeginn getrennt. · [90e702794]

<a id="bereich-2"></a>
## 2. Frame-Editor und gemeinsame Einstellungen

### Bis Beta 9

- **Neu** · Spieler, Ziel, Fokus, Begleiter, abgeleitete Ziele, Bosse und Arena haben eigene Arbeitsbereiche mit Vorschau, Teileliste und Einstellungen. Party, Raid und Mythic Raid werden getrennt bearbeitet. · [46df712c1] · [63f1ddb15] · [1781385cb]
- **Neu** · Buffs, Debuffs, eigene Filter, Zauberlisten und Indikatoren bearbeitest du beim jeweiligen Frame. Du kannst direkt aus der Vorschau zur zugehörigen Einstellung springen. · [67d5f1066] · [4001e7940] · [2586041b1]
- **Neu** · „All frames“ führt in zehn Schritten durch Balkenfarbe, Textur, Schrift, Rand und Form, Texte, Porträt, Aurasymbole, Zauberleiste, Statussymbole sowie Absorbs und Effekte. · [aac424a71] · [37d5e4f1b]
- **Neu** · Gemeinsame Vorgaben gelten für verknüpfte Frames. Die Übersicht zeigt, welche Frames abweichen und welche eigenen Werte sie verwenden. · [80cf538a0] · [e20304f5e]
- **Neu** · Beim Überfahren eines eigenen Werts siehst du den Vergleich mit „All frames“. Du kannst den Frame wieder der Vorgabe folgen lassen. · [cf52f8ba5] · [83f9c88e5]
- **Neu** · Über die Ebenenliste gelangst du direkt zum gewählten Text, Statussymbol, Zauberindikator oder zur passenden Texturschicht. Mit Suite sind auch verfügbare Namensplaketten eingebunden. · [f58374b19] · [e56214fbc]
- **Neu** · Abhängige Zeilen bleiben ausgegraut sichtbar. Ein Hinweis nennt den nötigen Schalter oder die nötige Auswahl und verlinkt, wo möglich, dorthin. · [1513887a6] · [40c584155] · [35de095f5]
- **Neu** · Lange Listen lassen sich abschnittsweise einklappen und direkt im Editor filtern. Offene Gruppen werden gespeichert. · [550d084c5] · [b2daa9436] · [4e649cbd5]
- **Neu** · Zurück und Vorwärts merken sich Frame, Teil und Scrollposition. Jeder Frame behält seinen zuletzt bearbeiteten Abschnitt. · [59cf9cf1f] · [173818cbe] · [4ef16620a]
- **Neu** · Timer und globaler Cooldown stehen beim Spieler unter den Zauberleisten. Die Timer bleiben bei ausgeschaltetem Spielerframe einstellbar. · [50747a27e] · [e22bf55e3] · [e0c1cd3ec]
- **Neu** · Die Klassenressource steht unter dem Power-Balken. Alternative Mana und Extra Health haben eigene Schalter. · [711043b87] · [6b151b345]
- **Neu** · „My dots“ ist ein eigenständiger Teil mit Zauberauswahl, Pandemic und Reihenfolge. · [6b151b345]
- **Neu** · Einzel- und Gruppenframes lassen sich als ganze Module abschalten. Der Dialog erklärt, wann ein Neuladen zum vollständigen Entladen oder erneuten Start nötig ist. · [507ee11ac]
- **Geändert** · Richtungen lassen sich über ein Steuerkreuz wählen. Vor dem Überschreiben eigener Balkenmodi erscheint eine Warnung. Leere Textplätze erklären die gesperrte Schriftgröße. · [74bc5a4d6] · [2b74d85b2] · [887d7bde1]
- **Geändert** · Kompakte Überschriften, eingerückte Unteroptionen, abgerundete Schalter und mehr Kontrast machen aktive und inaktive Teile unterscheidbar. · [967b7a581] · [6c6837a48] · [0bb596cea]
- **Geändert** · Auswahlanimationen der Tabs, Dropdown-Pfeile, Klicktöne, Ausrichtung der Setup-Knöpfe und Beschriftung des Gruppenrasters wurden überarbeitet. · [6c6837a48] · [b2802636c]
- **Korrektur** · Statuskacheln reagieren wieder direkt auf die Checkbox. Das Zahnrad für Konturen liegt neben dem Farbfeld und verdeckt den Titel nicht mehr. · [af6bca1c9] · [c0e5536f9]
- **Korrektur** · Ausgetauschte Zeilen verschwinden nach einer Aktualisierung. Scrollbereich und Seitenabschnitte passen wieder zum tatsächlichen Inhalt. · [bd7f0cf69] · [9eb09fc47] · [5ffcd9612]
- **Korrektur** · „More parts“ erinnert sich an seinen Zustand. Ein einmaliger Direktsprung klappt geschlossene Abschnitte nicht dauerhaft auf. · [b686ba5f0] · [f05c3819c]
- **Korrektur** · Ausgeschaltete Module zeigen den aktuellen Profilzustand. Zurück und Vorwärts überspringen abgeschaltete Editoren. · [af23a3b37] · [9314b7265]
- **Korrektur** · Die Schaltfläche zum Öffnen von MSUF folgt dem aktiven Profil. Beschriftungen ausgeschalteter Teile bleiben lesbar. · [f6dadd389] · [422164d4f]
- **Korrektur** · Fokus und Fokusziel lassen sich in einem Schritt aktivieren. Rückgängig erreicht dabei auch den Fokusframe selbst. · [6db6ce86c] · [058d91643]

### Nach Beta 9

- **Korrektur** · Nach dem Tippen einer Ebenennummer bleibt die angeklickte Zeile unter der Maus. · [a13304994]
- **Korrektur** · Nicht färbbare Menüoberflächen sperren die Tönung. Lange Statusnamen erhalten zwei Zeilen unter dem Bild. · [54df4de95] · [27b0d3cfb]
- **Korrektur** · Zeilen mit Tooltip behalten die Hervorhebung unter der Maus. Farbpunkte und Zurücksetzen überdecken sich nicht mehr. · [bbd8fe793] · [04cd5a5d1]
- **Korrektur** · Der Modulschalter zeigt Text nur bei genügend Platz. Umgebrochene Beschreibungen und automatische Zeilenhöhen werden nach Breitenänderungen neu berechnet. · [7373014e7] · [484cb3bcd] · [4d75df2e4]
- **Korrektur** · Der Editor benennt die Textebene für Ebon Might, bricht den langen Elementarschamanen-Titel um und unterscheidet Hilfsschalter von Hauptschaltern. · [643f7a8c0] · [fd51d489b] · [ca7aefc5e]

<a id="bereich-3"></a>
## 3. Suche und Navigation

### Bis Beta 9

- **Neu** · Die Suche findet Zauber über Namen oder ID in Vorgaben, eigenen Auren und Zauberindikatoren. · [343df2fe6]
- **Neu** · Du kannst nach Einstellungen, Seiten, Hilfe oder Suite filtern und über „Show more results“ weitere Treffer öffnen. · [343df2fe6]
- **Neu** · Die Suche versteht mehr natürlich formulierte deutsche und englische Fragen, zusammengezogene Begriffe und Tippfehler. Treffer zeigen den Weg zur Einstellung. · [343df2fe6] · [93e805a31] · [9b7e9069a]
- **Neu** · Gleichartige Treffer mehrerer Frames werden zusammengefasst. Echte Optionen stehen vor internen Aufklappschaltern. Doppelte Abschnittstreffer entfallen. · [7243bc864] · [4d4d50031]
- **Neu** · Schalter lassen sich direkt im Suchergebnis bedienen. „On“ und „Off“ zeigen den Zustand an. · [fdd0fef59] · [4d4d50031]
- **Neu** · Die Anfrage bleibt beim Seitenwechsel erhalten. Der Editor hebt die Zielzeile hervor und kehrt beim Leeren des Filters zur bisherigen Scrollposition zurück. · [0cc25b1b0] · [4ef16620a]
- **Neu** · Treffer der lokalen Suche sind nach dem zugehörigen Teil sortiert. Die aktive Auswahl wird in den sichtbaren Bereich gescrollt. · [731b65396] · [4e649cbd5]
- **Korrektur** · Die Suche nach dem Abstand von Gruppenmitgliedszielen öffnet die Party-Einstellung auch aus dem Raid-Editor. Dispel- und Prioritätsbegriffe führen genauer zum passenden Schalter. · [70eb58c42] · [12e2ce4b1]
- **Korrektur** · Treffer zu Timerleisten, Ziel- und Fokuszauberleisten sowie Ankerpunkten öffnen die zuständige Zeile. · [c029a3aa2] · [9533436ec] · [bb9fe4c0a]
- **Korrektur** · Eine Anfrage aus einem einzelnen Schaltwort kann ohne Treffer enden. Gelöschte Anfragen bleiben beim Schließen leer. Die Tippfehlersuche setzt auch größere Suchen fort. · [2d5561baf] · [d3c6ef25f] · [14a695f20]
- **Korrektur** · Namens- und Schriftstiltreffer öffnen den richtigen Frame. Ausgeschriebene Ordnungszahlen führen zum ersten bis fünften Container. · [c4b7d9945] · [7abf86506]
- **Korrektur** · Neue Zauber sind nach dem Hinzufügen auffindbar, entfernte verschwinden. Umsortieren aus der Suche wird im eigenen Profil gespeichert. · [a68016d6a] · [321381cab]
- **Korrektur** · „Guides“ und „Animate“ schalten die Vorschau aus der Suche heraus um. „Ping“ wird in lokalen Filtern nicht mehr zu „Sound“. · [e6c741968] · [8a1f637ef]
- **Korrektur** · Treffer öffnen die richtige Auraliste oder gesperrte Zeile. Nach der Einrichtung werden neu verfügbare Ziele berücksichtigt. · [1217360fa] · [e3126be47]
- **Korrektur** · Ebenen-, Zauber- und Profilfilter erkennen Kleinbuchstaben auch bei Akzenten und kyrillischen Namen. · [73558abc6]

### Nach Beta 9

- **Korrektur** · Nicht verfügbare nummerierte Ressourcenfarben verschwinden aus den Treffern. Einmal Zurück bringt dich zur vorherigen Seite. · [3aa831f75] · [67b388349]
- **Korrektur** · Zauber in eigenen Containern und die Mitte der Eckindikatoren sind auffindbar. Aus beiden alten Sperrlisten entfernte Zauber bleiben weg. · [126f66f0f] · [cde9bd8fc] · [47be82128]
- **Korrektur** · Gekürzte Namen enden an vollständigen Zeichen. Wörter für Seitensprünge lösen keine falschen Treffer mitten in einem anderen Wort aus. · [f50cc912e] · [9124775aa]
- **Korrektur** · Treffer für einzelne Statussymbole und Frame-Schalter öffnen genau die zugehörige Ansicht und bedienen den richtigen Schalter. · [e7a82f5da] · [a797b373a] · [a8ce06622] · [e4b56abe3]
- **Korrektur** · Nummerierte Bereiche, gemischte Buchstaben und Zahlen sowie übersetzte Texturschichten werden in beiden Suchansichten genauer zugeordnet. · [c2841e083] · [6c60e49db] · [ed122d8ab]
- **Korrektur** · Treffer für eigene Balkenkonturen führen zum zuständigen Editor. · [6e7430a5a]

<a id="bereich-4"></a>
## 4. Fenster, Bedienung und Darstellung

### Bis Beta 9

- **Neu** · Die Menüthemen „Modern MSUF“ und „Midnight Blue“ stehen nebeneinander zur Wahl. Midnight Blue behält die ursprüngliche Optik. · [176d33e96]
- **Neu** · Die Schriftliste enthält AvantGarde LT Book, Gotham Narrow Ultra, fünf Gilroy-Schnitte und ITC Avant Garde Gothic Book. · [3d10ea4b3] · [3c7c646f3]
- **Neu** · Unter 1044 Pixeln Menübreite klappt die Navigation automatisch zur Symbolleiste zusammen. Ein Knopf öffnet die vollständige Navigation vorübergehend. · [bc3cfce31] · [3fab333e3]
- **Geändert** · Das Optionsmodul wird während des Ladebildschirms vorbereitet. Beim ersten Öffnen erscheint bei Bedarf ein übersetzter Ladehinweis. Aufwendige Abschnitte bauen sich schrittweise auf. · [a9974063e] · [aa3b1a882] · [3b698fadc]
- **Geändert** · Die Swing-Seite baut zunächst die gewählte Hand auf. Bei geschlossenem Menü und Edit Mode entfällt wiederholte Arbeit an unsichtbaren Ansichten. · [d9851c511] · [76bcd278d] · [bc3433594]
- **Geändert** · Der Größenregler folgt dem Mauszeiger. Die Vorschau der Fensterskalierung wird auf einer eigenen Fläche animiert. · [bf2166737] · [f1e18e770]
- **Korrektur** · Beim Öffnen über Spielmenü oder Tastenkürzel wird ein Kampfbeginn während des Ladens berücksichtigt. · [de9049a82]
- **Korrektur** · Maßstab und Position richten sich nach dem verfügbaren Bildschirm. Die Titelleiste bleibt erreichbar und beim Herauszoomen kehrt die bevorzugte Größe zurück. · [1a5962e16] · [f852db4ad] · [4e034fcdc]
- **Korrektur** · Maximieren bleibt beim Schließen und bei geändertem Menümaßstab erhalten. Wiederherstellen bringt deine eigene Fenstergröße zurück. · [558a524b3]
- **Korrektur** · Dropdowns bleiben beim Scrollen an ihrer Zeile. Textur- und Cooldown-Auswahlen bleiben beim Öffnen eines Untermenüs offen. · [9b832ed78] · [1aea1d859] · [f7bc9d5f4]
- **Korrektur** · Verworfene Skalierungsentwürfe wandern nicht ins nächste Profil. Dashboard und Regler in der Fußleiste zeigen denselben Maßstab. · [e4605be47] · [338138449]
- **Korrektur** · Eine unlesbare Schriftdatei löst keine fortlaufenden Aktualisierungen sämtlicher Texte mehr aus. · [b1b432339]
- **Korrektur** · Ist die MSUF-Skalierung aus, bleiben spätere Änderungen an Blizzards UI-Skalierung bestehen. · [9515963b8]
- **Korrektur** · Bei älteren Profilen bleibt das Menüdesign erhalten, wenn du den Akzent änderst. · [c137a535f]

### Bis und nach Beta 9

- **Korrektur** · Neu geöffnete Fenster verwenden die aktuelle Farbpalette. Bereits verwendete Popups übernehmen eine neue Menüschrift. · [ed2295095] · [104bb683f]
- **Korrektur** · Die Sprachabfrage bleibt bei einem Klick im Kampf bestehen. Mehrere Module und Profile konkurrieren nicht mehr um dieselbe Neuladen-Abfrage. · [a648a2116] · [e369a104d]
- **Korrektur** · Zahlen werden beim Wechsel des Abschnitts auch ohne Enter übernommen. Boss-Aktualisierungsrate und Deckkraft akzeptieren die angezeigte Einheit. Ein Zahlenwert mit anschließendem Schritt wird einmal gespeichert. · [189154977] · [4ebcddd4f] · [b127faf0b]
- **Korrektur** · Eingabefelder zeigen den Fokusrahmen nur beim Tippen. Zeitfelder verstehen übersetzte Einheiten und zeigen etwa 90 Sekunden als 1:30. · [ba286de58] · [4f3a07989] · [b127faf0b]
- **Korrektur** · Profile, Versionshinweise, Farben und die rechte Gameplay-Spalte passen sich schmaleren Fenstern an. · [1f6000ce1] · [1680b1b21] · [ef506c160]

### Nach Beta 9

- **Korrektur** · Beim Wechsel durch den Verlauf bleiben keine veralteten Dropdown-Zeilen oder Hinweise stehen. · [96a409564]

<a id="bereich-5"></a>
## 5. Vorschau, Auswahl und Testfälle

### Bis Beta 9

- **Neu** · Unter „Sample“ kannst du sieben schwierige Situationen einzeln ausprobieren. Long name, Boss HP, Low HP, Absorb, Heal absorb, Full auras und Long cast verändern keine gespeicherten Spielwerte. · [fb34bf793]
- **Neu** · Beim Überfahren eines Teils leuchtet das Gegenstück in der Vorschau auf. Ausgewählte Teile werden markiert und können vergrößert betrachtet werden. · [0430de0f0] · [2bf5ff747] · [aadb938f1]
- **Neu** · Breite, Höhe, Größe und X/Y-Versatz stehen je nach Auswahl direkt an der Vorschau. Die beiden Gruppenmaße lassen sich gemeinsam zurücksetzen. · [241ff03ce] · [ee59937d1] · [8e1ad7af1] · [578da8bfc]
- **Neu** · Mehrere Elemente lassen sich mit Umschalt-Klick auswählen und gemeinsam in der Einzel- oder Gruppenvorschau verschieben. · [be7cbebbb]
- **Neu** · Bei Zaubersymbol, Name oder Zeit bleibt die komplette Leiste im Bild. Nach einem Ankerwechsel folgt die Ansicht der Auswahl. Eigenes Verschieben der Ansicht hat Vorrang. · [eaaf8ee7c] · [ff4d0083d]
- **Neu** · Mit Strg und Mausrad zoomst du. Ziehen am Hintergrund verschiebt den Ausschnitt. Tab wechselt zwischen übereinanderliegenden Griffen, ein Rechtsklick öffnet passende Aktionen. · [16200186d] · [8e1ad7af1]
- **Neu** · Neben dem einzelnen Gruppenmitglied zeigt eine kleine Gesamtansicht, wie sich Abstände, Zeilen, Spalten und Gruppengröße auf den Block auswirken. · [97f6a9cec] · [39f1a4168]
- **Neu** · Beim Überfahren geeigneter Dropdown-Einträge siehst du die Wirkung vor dem Speichern. · [86d761e3c] · [6391cfbcc]
- **Neu** · In Looks und Icon Skins lassen sich verschiedene Anordnungen der Vorschauflächen vergleichen. · [15a271711]
- **Neu** · Über den ausgewählten Text in der Vorschau erreichst du seine Farbe direkt. · [92af76626]
- **Neu** · Die Zauberleistenvorschau zeigt unterschiedliche Zauber- und Timerzustände. Testleisten sind auch außerhalb des Menüfensters verfügbar. · [d95477e4c] · [50e4e3e7b] · [fb34bf793]
- **Neu** · Aggro- und Prioritätstests aktualisieren die abgelöste Vorschau. Farbpunkte in den Überschriften öffnen Schild-, Heilabsorb- und Heilprognosefarben. · [677c67e37] · [f2fc9a85c]
- **Korrektur** · Die Auswahl stimmt nach Kampfrückkehr, Zurück-Navigation, Textplatzwechsel und Wiederverwendung einer Vorschau wieder. · [e6545d799] · [fce2f8a56]
- **Korrektur** · Die Teileliste springt beim Neuzählen nicht weg. Beim Kopieren bleiben die Status-Testmodi des Zielframes erhalten. · [ffdf97469] · [f6b583b3b]
- **Korrektur** · Ein Profilwechsel beendet laufende Ziehbewegungen. Ein gehaltener Regler schreibt nicht in das gerade gewählte Profil. · [34af8ea9c] · [cd1ef6251]
- **Korrektur** · Bei anderer Menüskalierung landen Zauberkacheln, Namen und Werttexte genau dort, wo du sie loslässt. · [a880f91f8] · [fec90b185]
- **Korrektur** · Ausgeschaltete Statussymbole verschwinden sofort. Testanzeigen enden beim Schließen, Profilwechsel, Neuladen oder Kampfbeginn. · [4e36a45c1] · [653e3ee36] · [675ef1351]
- **Korrektur** · „Motion“ nutzt gewählte Kampf- und Wiederbelebungssymbole, das eingestellte Zeitformat und den eigenen Zeitschalter der Arena. · [cefec7fee] · [53095c849] · [28c0ee6c6]
- **Korrektur** · Nach dem Animationstest zeigen Gruppen echte Lebens- und Ressourcenwerte. Deaktivierte Status- und Zaubersymbole bleiben auch im Test ausgeblendet. · [2fce53e4f] · [8d58e3489] · [42dd431b9]
- **Korrektur** · Ein Klick auf das gemeinsame Porträt öffnet die Typauswahl. Vorschauen von Schrift, Absorbs und Namensformat entsprechen dem gewählten Eintrag. · [70f41ce13] · [8010b5b11]
- **Korrektur** · Ein Klick ohne Bewegung behält „Fit“ bei. Beim Start einer Verschiebung springt der Ausschnitt nicht und die Strecke stimmt mit der Mausbewegung überein. · [30b65d462] · [154cb8e46] · [0b8c68823]
- **Korrektur** · Geerbte Zaubersymbole lassen sich in ihrer ursprünglichen Größe ändern. Zurücksetzen stellt die Standardposition her. Der Platzhaltergriff erscheint nur beim Einfügen. · [145482394] · [234e81f22] · [e074c2ede]
- **Korrektur** · Porträt-Auren verändern beim Ziehen nicht die separate Reihe. Rollenfilter entfernen unsichtbare Griffe. Kombinierte Aurabalken haben nur einen Griff. · [c85b541f2] · [cfd9ab8f8] · [e86a50626]
- **Korrektur** · Die Haltungsprobe zeigt die aktive Form. Neue Muster können alle Statussymbole gleichzeitig und wieder den eigenen Rollensatz zeigen. · [8fb0c7c3d] · [f23e189eb]
- **Korrektur** · Beim Loslassen zählt die letzte Mausbewegung. Zusatzleisten des Spielers bleiben nach einer Größenänderung sichtbar. · [07d11c77b] · [c5dcf739f]

### Nach Beta 9

- **Korrektur** · Die Vergrößerung endet, wenn der nächste Teil kein passendes Ziel hat. Lange Hilfetexte zu den Bedienelementen werden umgebrochen. · [8fed68f2c] · [7758a23eb]
- **Korrektur** · Arena-Muster färben Porträtränder und Konturen nach Klasse. Ausgeschaltete Boss- und Arena-Texte oder -Balken bleiben auch am echten Frame aus. · [f556bdbc4] · [c5906b0b4]
- **Korrektur** · Nach Motion übernehmen echte Balken wieder den vom Spiel gelieferten Wertebereich, auch bei geschützten Maximalwerten. · [bd93d7050] · [fdd1c39d5]
- **Korrektur** · Buff-Abdeckung liegt in der richtigen Vorschau-Ebene. Ein ausgefiltertes Level blendet das gesamte Abzeichen aus. · [78b3697f3] · [de5bb8f52]
- **Korrektur** · Beim Vergleich anderer Profile stammen Schrift, Textfarben, Hintergrund, geerbte Gruppentexturen und Namenslängen aus dem gerade betrachteten Profil. · [8d2260ffe] · [fdc47b24b] · [a10d787c0]
- **Korrektur** · Muster verwenden die gewählten Klassen- und NPC-Farben. Vergleichskarten verändern keine aktiven Levelfarben. · [f39dc92b2] · [c85b0bc5f] · [6cc64948f] · [ae22766bc]
- **Korrektur** · Filterwechsel hinterlassen keine fremden Aurasymbole. Auswahlhinweise bleiben unter Farbfenstern lesbar. Geschützte Größenwechsel bewahren Zoom und Layout. · [451f8e3c5] · [6db9450f6] · [d3900ac4c]

<a id="bereich-6"></a>
## 6. Edit Mode, Anker und Bewegung

### Bis Beta 9

- **Neu** · „Move on screen“ minimiert das Menü und wählt den passenden Frame oder die Gruppe. Beim Beenden kehrt das Menü zurück, sofern du das Fenster nicht selbst übernommen hast oder ein Kampf begonnen hat. · [0e349f048]
- **Neu** · Einzelne Frames und ganze Auragruppen lassen sich mit Umschalt-Klick zusammen auswählen, ziehen und per Pfeiltasten verschieben. · [edac16b48] · [d93d063b4]
- **Neu** · Suche verdeckte Elemente und Auragruppen im Auswahlmenü nach Namen. Im Popup blendet „Only show this“ andere Elemente für die Dauer der Bearbeitung aus. · [9e31300c6] · [dc9db8223] · [3fe2756b7]
- **Neu** · In der Werkzeugleiste bleibt „Selected only“ auch nach dem Schließen des Popups aktiv. „Show all“ holt alle Elemente zurück. · [9e31300c6] · [dc9db8223]
- **Neu** · Beim Ziehen siehst du Lücken zu Nachbarn, auch an Zauberleisten. Die Auswahl zeigt, welche Frames gemeinsam bewegt werden. · [dc9db8223] · [0c3d66efc]
- **Neu** · Ankerziel, eigener Bezugspunkt, Gegenpunkt und X/Y-Abstand sind direkt editierbar. Zahlenfelder akzeptieren Punkt und Komma. · [9b9e898dd]
- **Neu** · Unterstützte Frames lassen sich an der ersten Cooldown-Reihe ausrichten. Den Ursprung des Cooldown-Layouts kannst du anpassen. · [9b9e898dd] · [ef2d475d7]
- **Neu** · Popups lassen sich aufziehen. Rechtsklick stellt 100 % wieder her. Das Mausrad verändert am jeweiligen Schalter Rasterweite oder Hintergrunddeckkraft. · [cc0831cb3]
- **Neu** · Die Cast-Schaltfläche im Frame-Popup führt zur eigenen oder zur gemeinsamen Zauberleiste. · [a30fdab7f]
- **Neu** · Die Raid-Probe lässt sich von 10 bis 40 Spielern einstellen. Boss- und Arena-Abstände sind direkt im Popup erreichbar. · [7da65d888] · [331e1e5e4]
- **Neu** · Beim Platzieren von Einzel-, Gruppen- und Zauberleisten zeigt der Edit Mode die wirksamen Bildschirmmaße. · [de8babeca]
- **Neu** · Bei passender Suite-Version lässt sich der Kontrollverlust-Hinweis mit einer Probe am Blizzard-Anker platzieren. · [4fe9b4c1e]
- **Geändert** · Das blaue Logo blendet sich animiert ein. Beim Ziehen einer Gruppe oder Aura sind ortsfeste Einrastziele sichtbar. · [915f1f98d] · [ba1fd3009]
- **Korrektur** · Beim Einstieg über eine Frame-Seite bleiben andere Frames beweglich. Ein Klick ohne Bewegung startet keinen Drag. Schnelles Loslassen oder ein abgebrochener Drag hinterlässt die richtige Position. · [a0ef48eca] · [349ee1065] · [be465ca82]
- **Korrektur** · Popups bleiben am Bildschirmrand erreichbar, behalten beim Skalieren ihre Position und passen sich der verfügbaren Fläche an. · [f013a0134] · [b92d7093e] · [c00d1b816]
- **Korrektur** · Die Werkzeugleiste macht dem Menü Platz. Sie bleibt auch bei seitlicher Anordnung und großem UI-Maßstab erreichbar, ohne überlappende Knöpfe. · [40d45332b] · [d4e785a9e] · [a60180aab] · [ae54c1efd]
- **Korrektur** · Der Kampftimer bleibt im zulässigen Bereich. Ein Pfeilschritt erhält die andere Achse. Ungültig große Koordinaten schieben Elemente nicht ins Aus. · [a97356ea4] · [59aafd443]
- **Korrektur** · Auswahl per Liste, Klick oder Ziehen legt fest, was Pfeile und Reset bewegen. Eine ältere Gruppenauswahl wird gelöst. · [9a6e784a4] · [7f14393b0] · [34554d697]
- **Korrektur** · Skalierte Anker verfälschen den Mausweg von Party und Raid nicht mehr. Prioritätsframes bleiben an der gespeicherten Stelle. · [a6f3f5abf] · [09a23707b] · [d4f154620]
- **Korrektur** · Undo und Verwerfen verändern kein fremdes Blizzard-Layout. Eigene Bewegungen in einem frisch angelegten Layout sind rückgängig zu machen. Abgelehnte Layoutnamen werden erkannt. · [741daf5aa] · [9bc9d1050] · [927a7e616]
- **Korrektur** · Escape schließt zuerst die Überlappungsliste. Verschieben und Zurücksetzen treffen die ausgewählte Auragruppe statt des zuvor gewählten Frames. · [0cc19d9df] · [331635b09]
- **Korrektur** · Anhängende Elemente rasten nicht an ihrer eigenen Gruppe ein und bewegen sich nicht doppelt. Am Namen befestigte Statustexte folgen ihm. · [434fa4c58] · [35c76999b] · [81ab0e7ae]
- **Korrektur** · Blizzards eigener Tooltip-Rahmen bleibt erhalten, wenn der MSUF-Modus zuerst endet. Beim Ankerwählen verschwinden störende Hover-Hinweise. · [28ac55c18] · [15cc02eb6]
- **Korrektur** · Einzeln bewegte Buffs und Debuffs rasten an der sichtbaren Position ein. Die volle Mausstrecke zählt. Begleiter-Auren behalten beim ersten Ziehen ihre Höhe. · [54b865965] · [037bf8aaa] · [a540bf7ef]
- **Korrektur** · Reset folgt dem benannten Element der Werkzeugleiste trotz offenem Fremd-Popup. Pfeiltasten halten gruppierte Party- und Raidframes zusammen. · [1eec40aa4] · [61d9e2c1c]
- **Korrektur** · Deaktivierte Aurareihen bleiben aus. Reset setzt Buffs, Debuffs und Defensive Buffs an ihre Standardplätze. Begleiter-Auren öffnen ihr eigenes Popup. · [6aae08f55] · [b3f3bd118] · [2e10fcc7f]
- **Korrektur** · Begrenzungsrahmen folgen Fenster- und Maßstabsänderungen. Ein offenes Popup überschreibt beim nächsten Schritt keine neueren Menüwerte. · [3bd805a32] · [3c18602a3] · [d1b18b453]
- **Korrektur** · Reset stellt bei Gruppen auch Anheftung und Bezugspunkt wieder her. Andere Raidgrößen bleiben unberührt. · [f2087f1f8] · [7ef366601]
- **Korrektur** · Aktive, außerhalb des Kampfs verblassende Frames erscheinen beim Öffnen. Abgeschaltete Frames bleiben verborgen. · [f0b242b7f] · [e375bfc95]
- **Korrektur** · Die Historie erhält skalierte Gruppenbewegungen, feine Auraverschiebungen und genaue Größen. Gekoppelte Popup-Maße bleiben im gültigen Bereich. · [011cf95d0] · [04f087668]
- **Korrektur** · Pfeiltasten bewegen Gruppen auch bei kleinem UI-Maßstab. Eine ohne Auswahl geschlossene Liste gibt das automatische Ausblenden der Leiste wieder frei. · [e61a92ced] · [117760eb5]
- **Korrektur** · Schließt ein Kampf den Edit Mode, stehen Party und Raid wieder am gespeicherten Platz. Positionsreset und /msuf reset setzen angehängte Frames neben ihren Anker. · [e99f1bd5a] · [226008177]
- **Korrektur** · Der Größengriff speichert die Position mit. Angeklickte Frames sind neben dem offenen Menü markiert. Statussymbole und Texte starten am sichtbaren Platz. · [2c9483fa7] · [14bb65045] · [dbf132099]

### Bis und nach Beta 9

- **Korrektur** · Gesperrte Seitenverhältnisse bleiben bei verschiedenen Raidgrößen, halb eingegebenen Maßen und dem Speichern über eine andere Schaltfläche erhalten. · [1551d2ea6] · [6e97f1077] · [5b9eb8d97]

### Nach Beta 9

- **Korrektur** · Tooltip-Proben stehen am echten Öffnungsort und verdecken den Namen nicht. Am Mauszeiger entfällt der freie Griff. Tooltip, Timer und Bossmarker erzeugen beim Ziehen einen Undo-Schritt. · [3cd226179] · [f2840d9e4] · [6bc3a7f86] · [efe550bab]
- **Korrektur** · Ankerhinweise stehen über der Werkzeugleiste. Die zuletzt angeklickte Auswahl reagiert auf Pfeile. Beenden und Verwerfen schließen auch die Ankerauswahl. · [5863aa282] · [28887494f] · [46f1426d3]
- **Korrektur** · Unveränderte oder ungültige Castbar-Maße erhalten die automatische Breite. Tab wechselt zwischen Karten. Das Größenfenster bewegt nur den gewählten Frame. · [aeb7563d9] · [1968e3112]
- **Korrektur** · Eigene Auracontainer zeigen auch ohne aktive Reihe ihren eigenen Stil. Die gewählte Reihe bleibt nach dem Schließen des Popups im Fokus. · [bafac8017] · [114bfaeca]
- **Korrektur** · An vertikalen Leisten bleibt Platz für Hinweise. Nach dem Überfahren einer Rasterfarbe kehrt die aktuelle Farbe zurück. · [f6c3c19a6] · [553c91843]
- **Korrektur** · Links andocken kollidiert nicht mehr mit Chatlinks. Bruchteile von Gruppenkoordinaten bleiben erhalten. Gemeinsame Auragriffe verwenden die übersetzte Reihe. · [aa7763439] · [51fb0fe4e] · [5d0ccd291]

<a id="bereich-7"></a>
## 7. Looks, Formen, Texturen und Farben

### Bis Beta 9

- **Neu** · Direkt in den Frame-Editoren lassen sich Looks für Einheiten und Gruppen vergleichen. Neben dem Standard stehen Blizzard, Modern Dark, Wayfarer und Yulu auch ohne Suite zur Verfügung. · [a0426a070] · [24d40e4e1]
- **Neu** · Das Ausprobieren eines Looks wird als zusammengehörige Änderung behandelt. Du kannst die vorige globale Schrift wiederherstellen. · [7b8d0d55f] · [b52c88ce3]
- **Neu** · Eine gemeinsame Formauswahl koordiniert eckige, abgerundete oder schräge Frames, unterstützte Ressourcen, Castbars und Symbole. Die Schräge hat fünf Stärken, bei runden Symbolen lässt sich die Rundung abstufen. · [1f7498b23] · [229549748]
- **Neu** · Segmentierte Texturen stehen horizontal und vertikal zur Verfügung. Gesundheit und Power haben eigene Füllrichtungen, Texturen lassen sich pro Frame wählen. Auch Gruppenbalken bekommen Unterteilungen. · [080a6b8f2] · [aa15a5039]
- **Neu** · Der HP-Verlauf führt bei sinkendem Leben von Grün oder der Klassenfarbe nach Rot. Die Wirkung ist auf Einzel- und Gruppenframes sichtbar. · [bbbbeee04]
- **Neu** · „Blizzard Absorb“ und „Blizzard Heal Absorb“ bringen die gestreiften Schildtexturen für positive und negative Absorbs. · [75d970867]
- **Neu** · Das Farbfeld kann eine Vorschau einfärben. Solange der Farbwähler offen ist, siehst du die bearbeitete Farbe auch auf den betroffenen echten Frames. · [89a8cc59a] · [d8fd6d508]
- **Geändert** · Der Farbwähler meldet gespeicherte Farben und die Grenze von 27 Plätzen. Rechtsklick entfernt eine gespeicherte Farbe. · [89a8cc59a]
- **Geändert** · Icon Skins zeigt seine Einsatzbereiche. Form- und Skin-Ausnahmen lassen sich gemeinsam zurücksetzen. Lichtkanten passen sich geformten Rändern an. · [8c863e5c2] · [b01f4b410]
- **Korrektur** · Beim Wechsel zwischen Ecken oder Frames bleibt die Palette beim gewählten Element. Lokale und geerbte Namensfarben sind getrennt. · [eac09f377] · [af9e4a215]
- **Korrektur** · Die Standard-Skin erreicht alle verfügbaren Bereiche. Abbrechen der Gruppenabfrage lässt die bisherigen Symbolformen unangetastet. · [f7a6981cc] · [425e2cfe6]
- **Korrektur** · Ein Look löst geerbte HP-Farben korrekt auf und bewahrt Heiler-Mana-Maße, Segensprioritäten, Debufffilter, Zauberreihenfolge und abgeschaltete Absorbs. · [077b94bcc] · [ff6621bae] · [607d37f1d]
- **Korrektur** · Beim Wechsel von geteilten Balken oder beim Umschalten der Form werden Texturschichten sofort wieder an die Kontur angepasst. · [feb9703fc] · [a56d33b7f]
- **Korrektur** · Der Farbwähler öffnet an der zuletzt gewählten Stelle. „Alle Konturen“ aktualisiert auch in einem offenen Fenster die betroffenen Rahmen. · [a26e404b1] · [2f3ad6c3a]
- **Korrektur** · Yulu zeigt ohne Suite sein eigenes Artwork. Modern Dark zeigt den vollständigen Raid statt nur fünf Mitglieder. · [db84eb7a7] · [5ae0a280b]
- **Korrektur** · Das Zurücksetzen der Farben behält den eigenen Menüakzent und lässt getrennt verwaltete NPC-Typfarben in Ruhe. · [6efb35fcd] · [8385a8506]
- **Korrektur** · Abbrechen stellt für jeden einzelnen Frame und jede Gruppe Farbe und geerbte Transparenz wieder her. Eigene Gruppenfarben bleiben bei globalen Änderungen vollständig erhalten. · [505580179] · [bb620feba] · [14d7e9d4f]
- **Korrektur** · Die Konturebene wird sofort sichtbar. Raid und Mythic Raid behalten getrennte Konturen in Übersicht und Popup. · [a1b655709] · [79880303a]
- **Korrektur** · Die Textfarbpunkte eines Gruppenlooks wirken nur auf diese Gruppe. Texturschichtfarben erreichen auch Arenaframes. · [b79ad3ecd] · [ddfe03dc9]
- **Korrektur** · Farben-Reset erhält Gruppentexturen und Deckkraft, setzt aber Farben der Texturschichten und Ressourcenmarkierungen zurück. · [b2251c5c6] · [a424de2c7] · [d2e3d3e06]
- **Korrektur** · Reines Weiß bleibt als gewählte Namensfarbe erhalten. Ein gemeinsamer HP-Verlauf verändert den Power-Verlauf nicht. Abbrechen stellt je Auratyp Rand und Schatten wieder her. · [b08401c7c] · [b5d9a5cc6] · [7f4528e80]
- **Korrektur** · Eine durch Kampf unterbrochene Rundungsänderung wird danach angewendet. Texturschichten behalten beim Wechsel ihres Bezugsframes die richtige Tiefe. · [ea0c72b2f] · [0a7f6dd1d]
- **Korrektur** · Eine Look-Karte berücksichtigt auch Hervorhebungen, Verläufe und Statussymbole. Bei erneuter Auswahl eines bereits passenden Looks wird erklärt, warum sich nichts ändert. · [7a2cdfd41] · [b0f50aa0a]
- **Korrektur** · Das Zurücksetzen von Balken und Schrift entfernt lokale Farbmodi und Hintergründe. „All frames“ stellt die eckige Ausgangsform wieder her. · [dca2f509b] · [3435a3eba] · [bbcdd0758]
- **Korrektur** · Eigene Schriftwerte bleiben einzeln zugeordnet. Geerbte Farben sind gesperrt. Leere Rand- und Hintergrundwerte, Schattierung, HP-Verlauf und Frame-Farbe entsprechen der tatsächlichen Darstellung. · [8cffe1845] · [c86ba7740] · [f6be1a241]
- **Korrektur** · Die Galerie bleibt im Abschnitt. Eine Deckkraftänderung dunkelt einen geerbten Power-Hintergrund im Dark Mode nicht doppelt ab. · [35b9a8ca4] · [e2f28cc29]
- **Korrektur** · Abbrechen speichert keine bloß angezeigte Begleiter- oder Hintergrundfarbe. Verlaufsreset erfasst Arena, einzelne Frames und Gruppen. · [57497787c] · [a6efc4a6f] · [ff57f5f48]
- **Korrektur** · Die Randfarbe ändert nur die gewählte Gruppe. Texturen aus der Liste funktionieren auch nach eigenen Pfaden, Atlasgrafiken oder einer MSUF-Textur. · [236623c31] · [7f6b78151]

### Bis und nach Beta 9

- **Korrektur** · Beim Reset von Icon Skins werden auch PvP-Schmuckstück und Fokus-Unterbrechungssymbol auf ihre Standardform gesetzt. · [f8563b528] · [f3e6f172a]

### Nach Beta 9

- **Korrektur** · „Reset bars“ erfasst eigene Schildtexturen, Hervorhebungsreihenfolge und Bossziel-Markierung. Änderung und Undo sind sofort am Frame sichtbar. · [38d2e1174] · [e6492afe6] · [53caca357]
- **Korrektur** · Balken- und Schriftreset nimmt auch eigene Power-Texturen zurück. Die Prioritätszeile des Bossziels zeigt die gespeicherte Farbe. · [563d2b181] · [42f79f451]
- **Korrektur** · Gemeinsame Farbnamen sind übersetzt. Beschriftungen im Farbwähler passen auch in längeren Übersetzungen. · [dcdaa92c4] · [8aed6d25a]
- **Korrektur** · Die wirkungslose Deckkraft für Heilabsorb ist gesperrt. Abbrechen stellt den Vorschauhintergrund wieder her. Eine eingegebene Farbe darf dem geerbten Wert entsprechen. · [36808a139] · [3bcc98434]
- **Korrektur** · Geformte Frames behalten Hervorhebungen bei versteckter Kontur. Klassenfarbige Texturschichten folgen Farbänderungen. · [9a51612ed] · [cb3dfb632]
- **Korrektur** · Die Bossziel-Hervorhebung bleibt beim Ändern der Geometrie und beim Neuzeichnen der Ränder in der Vorschau erhalten. · [034cfaa74] · [10293dcb3]
- **Korrektur** · Registrierte Texturen werden auch bei pfadähnlichen Namen erkannt. Eigene Schichten des Zielframes stehen vor Kampfbeginn bereit. · [b15a5cafc] · [a591add4e]
- **Korrektur** · Der Hinweis auf die Standardfarbe verschwindet nach Entfernen der letzten Ausnahme. · [a73939db6]

<a id="bereich-8"></a>
## 8. Gesundheit, Schilde, Reichweite und Texte

### Bis Beta 9

- **Korrektur** · Bei eingeschränkten Lebens- oder Absorbwerten bleiben Effekte, Textzusätze und die Skala der Heilprognose verwendbar. · [443bf1e31] · [974ce321e] · [7cd00e790]
- **Korrektur** · Auf niedrigen Frames haben Lebens- und Powertexte wieder Platz. Abgelöster Powertext ist auf hellen Füllungen lesbarer. · [b211747a5] · [c5e67bf02]
- **Korrektur** · Kompakte Lebens- und Powerzahlen auf 12.2 berücksichtigen das Dezimalkomma. Die Prozentanzeige behält ihre eigene Formatierung. · [d0112b170]
- **Korrektur** · Wird Reichweiten-Fading für Gesundheit ausgeschaltet, kehren Füllung, Hintergrund und Schilde zur vorgesehenen Deckkraft zurück. · [ff0b2b08a] · [69264eb71]
- **Korrektur** · Änderungen an Schadens- und Heilfarben erreichen Party und Raid sofort. Verlaufs-, Glanz- und Verlusteffekte folgen globaler Übernahme und Reset. · [996bac4e2] · [041b91fcd]
- **Korrektur** · Der Schildstreifen bei vollem Leben folgt einem Zielwechsel sofort. „Follow HP“ folgt auch feindlichen Zielen und funktioniert unabhängig von der Heilprognose. · [a4e1dabc1] · [1d47b3a7e] · [82a426580]
- **Korrektur** · Fokus und Bosse verblassen auch dann, wenn nur sie sich bewegen und anschließend stehen bleiben. Schnelle Zielwechsel blockieren ihre Reichweitenprüfung nicht mehr. · [78b9ff658] · [645927dc3]
- **Korrektur** · Der mittlere kompakte HP-Text respektiert das ausgeblendete Prozentzeichen. Reine Absorb-Felder übernehmen HP-Farbe und Deckkraft. Gespiegelte Texte behalten ihre Farbe nach Schriftwechsel. · [9505b8242] · [42db369b4] · [66afb9eb6]
- **Korrektur** · Ziel und Begleiterziel aktualisieren die Verletztenanzeige. Wiederbelebte NPCs erhalten ihre Reaktionsfarbe zurück. Gespiegelte Spieler-HP bleiben nach verzögerten Updates aktuell. · [874f7f65a] · [075482b97] · [37aaf159c]
- **Korrektur** · Erneut aktivierte Textplätze werden wieder gefüllt. Ein an Gesundheit gekoppelter Power-Hintergrund folgt Farbänderungen. · [b6f5e92bd] · [3f1a50a9a]
- **Korrektur** · Fokus, Ziel des Ziels und Begleiter verblassen auch im Kampf. Edit Mode übernimmt keine veraltete Zielentfernung. · [35092daef] · [04d16a06a]
- **Korrektur** · Der HP-Schwellenwert greift bei geänderter Reichweite oder Einstellung. Nach Ende des HP-Fades gilt wieder das Reichweiten-Fading. Schilde und Heilungen behalten es bei Farbwechsel. · [d0c9d0fc9] · [d54296c58] · [040301100]
- **Korrektur** · Auf Clients mit eingeschränkten Werten bleiben Balkenfarben, HP-Fades, Absorb-Überlauf und Reichweitenhervorhebungen funktionsfähig, soweit die Daten zugänglich sind. · [b58df2331] · [62ce3ebcc] · [a6fc72137]
- **Korrektur** · Effektstärke und Reichweiten-Fading wirken gemeinsam. Das Dropdown zeigt die eingestellte Effektfarbe. Verblasste Füllungen kehren beim Wiedereinblenden zurück. · [846906e53] · [604b0a871] · [f0e0a636b]
- **Korrektur** · Eigener Spieler-HP-Text kann wieder weiß sein. Volle Balkendeckkraft überschreibt die Stärke der Heil- und Verlusteffekte nicht. Neue Farben erhalten die Transparenz. · [e6656d659] · [d4cf8fa46] · [ae400e942]

### Nach Beta 9

- **Korrektur** · Beim Wechsel auf ein Ziel mit denselben Werten enden alte Schadens- und Heileffekte. HP- und Powertexte werden für die neue Einheit gezeichnet. · [d4f39fa41] · [ab035f1e6] · [8551612c5]
- **Korrektur** · Offline-Einheiten zeigen bei Klassenfarben keine veralteten Heil- und Schildbalken. Treffer und Farbwechsel erhalten Effektdeckkraft und Reichweiten-Fading. · [e7f7524e9] · [f1a30f29b]

<a id="bereich-9"></a>
## 9. Namen, Porträts und Status

### Bis Beta 9

- **Korrektur** · Northern-Sky-Spitznamen werden dem richtigen Spieler zugeordnet, auch bei gleichen Namen auf anderen Realms und zwischengespeicherten Namen vom eigenen Realm. · [686c63459] · [06dfb7a0a]
- **Korrektur** · Im Kampf geänderte oder erstmals gelesene Namen erscheinen nach Kampfende. Gleichnamige Begleiter und NPCs erhalten keinen Spielernamen. · [52616c56f] · [1d7631b7c] · [5aeb85c95] · [5262cfc12]
- **Korrektur** · Der eingebettete Name des Zielziels folgt Spitznamen, eigener Farbe und dem Namensschalter des Ziels. · [37d221604] · [dde02e38e] · [fc2cba9c0]
- **Korrektur** · Statussymbole behalten die eingestellte Größe unabhängig von der Namensschrift. Das runde Levelabzeichen sitzt mittig. Leiter- und Assistentensymbole übernehmen den Midnight-Stil sofort. · [fac8ecc23] · [334e81860] · [f400095c1]
- **Korrektur** · Namenslänge und Auslassungspunkte überstehen Kopieren, globale Übernahme und Wiedererscheinen des Zielziels. Klassenfarben bleiben nach Layout- oder Schriftänderungen erhalten. · [0662ae754] · [ca795e88e] · [992573a98]
- **Korrektur** · Eigene Raidmarker bleiben bei Schriftwiederherstellung erhalten. Mit der Levelzahl verschwindet das Abzeichen. Seltene und Elite-Gegner nutzen die passenden Clientgrafiken. · [a2bfa1003] · [830b7e87b] · [beab44965]
- **Korrektur** · Verpasste Bereitschaftsabfragen erscheinen kurz, fertige Antworten verschwinden wieder. Neue AFK-Zeiten erscheinen nach dem Kampf und laufen bei versteckten Frames nicht weiter. · [af5b85bf2] · [0f66c7865] · [084b571bd]
- **Korrektur** · Die Bossnummer erscheint am echten Frame. Der AFK-Timer erhält nach Statuswechseln wieder die richtige Deckkraft. · [f25d15867] · [f4395ca2c]
- **Korrektur** · Symbole richten sich an sichtbaren Teilen aus. Reset stellt die gewählte Anzeige wieder her. Beim Verlassen des Menüs enden alle Statustests. · [0e2d5ca08] · [53e3b2a44] · [0a5a4730e]
- **Korrektur** · Die Kürzungspunkte verschwinden mit dem Namen und kehren mit ihm zurück. Gruppen verwenden das ausgewählte Namensformat, eingebettete Zielnamen ihre eigene Farbe. · [55ece311b] · [3958860e4]
- **Korrektur** · Eine klassenfarbige Texturschicht des Begleiters übernimmt beim Wechsel den neuen Begleiter. · [32c0044e7]
- **Korrektur** · Die Hintergrunddeckkraft des Porträts zeigt den tatsächlich geerbten Wert. · [1a37534ce]
- **Korrektur** · „Follow font color“ aktiviert keine Bedrohungsfarben. Bedrohungstext erhält nach Undo, Redo und Reset die richtige Farbe. · [d39b6886a] · [3d7e96c30]

### Nach Beta 9

- **Korrektur** · Gemeinsame Namenslängen beachten das Minimum des Einzelframes. Geteilte Statustextfarben nennen „All frames“ nur einmal. · [043de82b6] · [a84d9cfc4]
- **Korrektur** · Bereitschaft und AFK werden für jedes sichtbare Exemplar derselben Einheit aktualisiert. · [50abad222]
- **Korrektur** · Das Kampfsymbol einer Wurfwaffe ist richtig benannt. Der Porträtdrache berücksichtigt einen Reaktionswechsel in der Instanz. · [6df069c4f] · [67482f749]
- **Korrektur** · Eigene Namensfarben erhalten die eingestellte Textdeckkraft. · [662cf3ef8]

<a id="bereich-10"></a>
## 10. Party, Raid, Priorität und Begleiter

### Bis Beta 9

- **Neu** · Ziele von Partymitgliedern können als eigener Block oder direkt an einer beliebigen Seite des Mitglieds stehen. Abstand, Textur und Farbe sind einstellbar. Angeheftete Balken folgen dem Mitglied auch in der Vorschau. · [51025593e] · [d260f39a2]
- **Geändert** · Auch Mitgliedsziele, Gruppenbegleiter und verbündete Bosse erhalten den abgerundeten Gruppenstil. · [51025593e]
- **Neu** · Eingehende Heilungen lassen sich auf Begleiterframes der Gruppe anzeigen. · [67762a9b9]
- **Neu** · Party-, Raid- und Prioritätseinstellungen lassen sich gezielter kopieren. Für die Raid-Ansichten gibt es zusammengehörige Kopier- und Reset-Aktionen. · [410e0d05b] · [460db72b5]
- **Korrektur** · Ein Mitglied, das während eines Instanzkampfs beitritt, erhält seinen angehefteten Zielbalken. · [b744dfbef] · [7e26a43d0]
- **Korrektur** · Übernommene Namensfarben, Konturen und Power-Texturen bleiben erhalten. Prioritätsframes folgen kopierten Raidtexturen, sofern sie davon erben. · [20dd7ed14] · [b92446229] · [6881b3fe7]
- **Korrektur** · Die Ebene eines Eckindikators verschiebt den vorhandenen Indikator. Es entsteht kein weiterer. Ohne eigenen Wert zeigt ein Zauberindikator die Gruppenebene. · [92712323a] · [ded6721aa]
- **Korrektur** · Offline-Spieler bleiben nach fremden Gruppenereignissen ausgeblendet. Eine geänderte Wartezeit gilt auch für bereits getrennte Mitglieder. · [793df7179] · [8f6d16604] · [10cdd74a1] · [ffce7399d]
- **Korrektur** · Ältere fehlerhafte Klassensortierungen blockieren die Sortierseite nicht mehr. Beim Kopieren von Mythic Raid wird dessen eigener Namensfarbmodus verwendet. · [edfc4988e] · [359770e8b]
- **Korrektur** · Mitgliedsziele erhalten nach Rückkehr zur Gruppenfarbe und nach Wiederbelebung ihre Farbe zurück. Bei Umbesetzung werden Name und Identität aktualisiert. · [f67d5bfff] · [7f44b2fa0] · [f7011b82a]
- **Korrektur** · Bei abgeschalteten Gruppenframes verschwinden auch Begleiter, Heiler-Mana, Mitgliedsziele, Zusatzbosse, Buff-Abdeckung und die Gruppenblöcke im Edit Mode. · [64271e37e] · [9c333e6af]
- **Korrektur** · Ziel- und Fokusmarkierungen verschwinden und erscheinen auf beiden Darstellungen eines zusätzlich angehefteten Spielers. · [f9bf85bd0]
- **Korrektur** · Am Frame befestigte Gruppen bleiben auch ohne Einzelmodul bei Kampf oder Größenwechsel an ihrem Platz. Gemeinsame Heilprognose erreicht Gruppen mit gemeinsamem Balkenstil. · [0fcd8bffa] · [6a98be118]
- **Korrektur** · Getrennte Raidgruppen belegen ihre volle Fläche. Prioritätsframes verdecken keine Mitglieder. Das Kürzel funktioniert bei Party im Raid und meldet belegte Plätze korrekt. · [386be21c5] · [1b12d6225] · [56213b10f]
- **Korrektur** · Die automatische Symbolgröße reagiert beim Über- und Unterschreiten von 15 oder 25 Mitgliedern. Die Raid-Probe folgt der simulierten Gruppengröße. · [ece74b144] · [aedbbe3d1]
- **Korrektur** · Der Tooltip wechselt mit dem Mitglied unter der Maus. Ein ausgeschlossener eigener Zielbalken bleibt außerhalb des Kampfs unsichtbar. · [86de3a6a0] · [008bb5b94]
- **Korrektur** · Der separate Zielblock aktualisiert sich nach dem ersten Einblenden. Zusatzblöcke reagieren auf geänderte Schlachtzugsschwierigkeit. · [2d0dcf5a6] · [ec9bd24c3]
- **Korrektur** · Bei Umgruppierungen stimmen Glanz, Namensfarbe, Klassenhintergrund und Reichweitenabdunklung wieder. Versteckte Gruppen belegen keinen Platz. · [fc3afda7e] · [2b418a92c] · [495e51620]
- **Korrektur** · Mythic Raid wird bei mythischen und unterstützten flexiblen mythischen Raids verwendet. Schlachtfeld und Schlachtzugsbrowser behalten ihr normales Layout. · [c3fd9f647] · [db91e35ec]
- **Korrektur** · Bei Rückkehr zu einer Rolle mit Power-Balken erscheint der Text wieder. Der Debuffstreifen wird auf Retail und Forever gezeichnet. · [7d7ce3e15] · [d57b02146]
- **Korrektur** · Ändert sich die Gruppe im Edit Mode, machen Muster den echten Frames Platz. Party- und Mythic-Muster folgen der Gruppengröße, auch bei Party im Raid. · [24e765640] · [d584f3714] · [cfaa45ef0]
- **Korrektur** · Bedrohungsrollen aus „All frames“ gelten auch für Gruppenränder und Eckindikatoren, solange keine eigene Wahl besteht. · [4d8adf325] · [2054b983c]
- **Korrektur** · Schrift, Rand und Farben aktualisieren sich unmittelbar im Muster. Power, Symbole und Auren passen zur Raidgröße. Spielerleben und Zielwechsel überschreiben die Beispieldaten nicht. · [33ca2a192] · [fbd7e4ad4] · [e35048e24]
- **Korrektur** · Begleitende Frames verschwinden im Haustierkampf. Rollenspezifische Balken und Statusgrafiken stimmen bei Gruppenwechsel zu Kampfbeginn. · [8e34f11d9] · [5c678603e] · [7fc1750e6]
- **Korrektur** · Nach einer Wiederbelebung oder eingeschränkten Aktualisierung zeigt die Raid-HP-Zahl wieder den aktuellen Prozentsatz. · [b97cc74c4] · [175fc7817]
- **Korrektur** · Der geöffnete Blizzard-Raidmanager bleibt sichtbar. Verborgene Knöpfe fangen keine Klicks mehr ab. · [c715179bf]
- **Korrektur** · Begleiter bleiben nach Änderung der Zeilenlänge in geraden Reihen. Über Varianten reaktivierte Frames nehmen Klicks an. Bei versteckter UI zurückgekehrte Mitglieder erscheinen wieder. · [15ea532bb] · [46fa7cd8f] · [9fdc76ef7]
- **Korrektur** · Undo und kopierte Looks erreichen angeheftete Frames sofort. Automatische Zaubersymbole folgen einem Spezialisierungswechsel. · [a9cc71fa9] · [f63bd84e8]

### Nach Beta 9

- **Neu** · Für das aktuelle Ziel in der Gruppe steht neben „Solid border“ ein nach innen auslaufender „Soft gradient“ zur Wahl. · [c30c1f19e]
- **Korrektur** · Leere erste Raidgruppen verdrängen spätere Spieler nicht mehr. Heiler-Mana erscheint, sobald die Rolle bekannt ist. · [742c2e956] · [ab26f84d3]
- **Korrektur** · Nach einem Wechsel des Frame-Anbieters fragen auch Reset und Undo nach einem Reload. Der Reset einer einzelnen Gruppe behält die gemeinsame Raidmanager-Auswahl. · [a4d9a5056] · [bac065117]
- **Korrektur** · Das Prioritätskürzel zeigt die Minustaste mit dem richtigen Namen. · [d00d3c80e]
- **Korrektur** · Vorschauen angehefteter Ziele erscheinen erst am platzierten Mitglied, verschwinden mit der zugehörigen Probe und beachten, ob du selbst eingeblendet bist. · [b2c69c64b] · [9f6d39a3c] · [b8dfd7d3a]
- **Korrektur** · Prioritätsframes docken an die gerade aktive Party-Vorschau an. · [52996a7bb]
- **Korrektur** · Zauberindikatoren reagieren nur im aktiven Zustand auf Spezialisierungen. Power-Farben übernehmen gemeinsame oder eigene Werte auch in Einrichtung und Edit Mode. · [54623bd35] · [0bf43ea38] · [5c6b5eb53] · [732724cf1]
- **Korrektur** · Nach Abschalten des Party-Ersatzes gehen die Raidframes wieder an Blizzard zurück. Solo wird kein auf diesem Client unzugängliches Mythic-Layout ausgewählt. · [3f97a6c38] · [c528379b5] · [ebf87de6d]

<a id="bereich-11"></a>
## 11. Auren, Filter und Zauberindikatoren

### Bis Beta 9

- **Neu** · Auf Retail 12.2 kann „Hide debuffs Blizzard hides“ in Gruppen dieselben Debuffs weglassen wie Blizzards Party- und Raidframes. Die Option setzt die entsprechende Clientfunktion voraus. · [d46322e98]
- **Neu** · „Round Up Duration Text (Global)“ gilt gemeinsam für Einzel- und Gruppenframes. Ohne Dezimalstellen werden aus 1,1 Sekunden wahlweise 2 oder 1. Dezimalangaben behalten ihre Genauigkeit. · [ab67bc888]
- **Neu** · Die Filter bieten je nach Client weitere eigene Effekte an, darunter „Important by me“, „Crowd control by me“ und „Raid in combat by me“. · [802762e3f]
- **Geändert** · „MSUF Highlights“ verwendet die ausgewählte Liste und berücksichtigt weiterhin die Sperrliste. Eigene Hervorhebungen können getrennt von den übrigen Filtern gepflegt werden. · [802762e3f]
- **Geändert** · Dispel-Optionen sind von den zugehörigen Randoptionen aus erreichbar. Auf kleinen Gruppensymbolen sind Restzeit und Stapel besser lesbar. · [089ce321e] · [a0869988a]
- **Korrektur** · Zweimaliges Umschalten stellt geerbte Filter wieder her. Gemeinsame Raid-Auratexte lassen sich für Raid und Mythic Raid zurückgeben. · [1d2f178c2] · [45b1f4d36]
- **Korrektur** · Änderungen gemeinsamer Boss- und Arena-Auren erreichen alle Plätze. Allein der Wechsel der Reihe oder das Öffnen des Editors überschreibt keine eigenen Bossgrößen. · [ccfdbcb8d] · [ac0e0ce79]
- **Korrektur** · „Custom Priority“ findet aktive Zauber weiter unten in der Liste, selbst wenn nur wenige Symbole sichtbar sein dürfen. · [59d8bbe04]
- **Korrektur** · Stiländerungen erreichen HoTs der Gruppenbegleiter sofort. Übernahmen bleiben beim Zielframe und erzeugen keine ungewollten eigenen Container. · [088df395f] · [bf5d8f8f9]
- **Korrektur** · Dispel-Ränder kehren nach Edit Mode und Balkenreset zurück, auch wenn gewöhnliche Buffs und Debuffs abgeschaltet sind. · [1edc793d1] · [deb8bde84]
- **Korrektur** · Auswahl defensiver Effekte, Umsortieren, Löschen eigener Buffs sowie Zauber-IDs und Wirkernamen im Tooltip lassen sich rückgängig machen. · [6a1960fb6] · [07b3fc261]
- **Korrektur** · Der Kampfscan sammelt auch nach einem manuellen Rescan weiter. Die Auswahl zeigt die im Kampf gefundenen Auren. · [b6301c2fe] · [4edd1b14e] · [ee8fd9e75]
- **Korrektur** · Ein Farb-Overlay hält den aktuellen Namen bei Änderungen anderer Container und nach dem Wiedereinblenden. · [21a3e9b56] · [24a6b5cbc]
- **Korrektur** · Eigene Defensivlisten bleiben auf ihre Freigabeliste begrenzt. Die maximale Dauer gilt auch für Erinnerungen und Effekte auf dem ganzen Frame. · [df28e6942] · [861f9eaaf]
- **Korrektur** · Defensivzauber einer anderen Klasse lassen sich per Eingabe verfolgen. Farbige Gegenstandslinks werden dem richtigen Zauber zugeordnet. · [61a0338ea] · [9e24585a4]
- **Korrektur** · „Only show my casts“ für eigene Gruppenzauber bleibt bei Synchronisation, Varianten und Importprüfung erhalten. · [5b26fba40]
- **Korrektur** · Beim Auswählen einer aktiven Aura stimmt „Block selected aura“ sofort. Ungültige Zauber-IDs, die sich nicht unverändert speichern lassen, werden abgewiesen. · [cbf237f83] · [21cab302d]
- **Korrektur** · Das Symbollimit bleibt bei null bedienbar. Eigene Buff- und Debuffreihen erhalten passende Sortierarten. Andere gesperrte Zauber unterdrücken keine gültigen Frame-Effekte. · [4d3f14752] · [5c4f8c4e4] · [8c356e5b9]
- **Korrektur** · Feste Debuffs zeigen gewählte Dispel-Ränder und Symbole. Die Deckkraft fließender Reihen bleibt getrennt von fest platzierten Erinnerungen. · [deef05298] · [63490371a]
- **Korrektur** · Eigene Versätze bleiben innerhalb der darstellbaren Werte. Ungültige Sortierungen werden abgefangen. · [e9e5c9062] · [5aee78f24]
- **Korrektur** · Versteckte Klassen behalten ihre Namensfarben. · [3aaf2c2c2]
- **Korrektur** · Darauf wartende oder festhängende Container aktualisieren sich bei Einheitenwechsel. Pandemic-Farben und Bufflimits stimmen wieder. · [389003129] · [33110db99]
- **Korrektur** · Als Zahl dargestellte Zauberindikatoren haben die Größe und Farbe der Vorschau. Ziel-DoTs erhalten nach dem Zurückkehren die passende Rahmenform. · [e419d0d53] · [1304f2693]
- **Korrektur** · Beim Verschieben bleiben kopierte Reihenstile erhalten. Dispel und Purge reagieren sofort auf Dicke, Ebene und Priorität der Kontur. · [2b2863686] · [cb236413c]
- **Korrektur** · Der Pandemic-Effekt funktioniert bei DoTs am Porträt. Bei fast gleichzeitigem Gruppen- und Kampfbeginn erscheinen die Auren des richtigen Mitglieds. · [be8a52f57] · [214523863]
- **Korrektur** · Purge-Tests erscheinen nur für Ziel und Fokus. Ältere Dauerbalken aktivieren „Show as Bars“ nicht erneut. Spieler-Defensivbuffs kehren beim Reset ans Porträt zurück. · [a7b07ca1c] · [1f1e9576e] · [42f038770]
- **Korrektur** · Die Begleiterseite zeigt den eigenen Dispel-Rand. Die Sperrliste macht auch Zauber aus früher versteckten Kategorien sichtbar. · [9ec130908] · [2ee31cf54]
- **Korrektur** · Vom Erinnerungslayout bestimmte Maße sind gesperrt. Begleiterränder und Filter folgen der aktiven Reihe. Porträteffekte bleiben am richtigen Frame. · [4e9879172] · [9191bfbda] · [66cca8d2a]
- **Korrektur** · Ausgeschaltete migrierte Dauerbalken bleiben aus. Undo und Redo stellen Blizzards Auraanzeige wieder her. Gruppen zeigen verfügbare Filter und Vorgabezauber. · [0c07e20b2] · [9abd43c87] · [939f2c96b]
- **Korrektur** · Beim gemeinsamen Positionsreset werden alle Boss- und Arena-Container erfasst. Versteckte Zauber bleiben beim Umsortieren verknüpfter Listen erhalten. · [3ed177a03] · [51f1a7f56]
- **Korrektur** · Runde Ränder werden nach aufgehobenen Einschränkungen nachgeholt. Verlassen des Edit Mode setzt keine unlesbare Deckkraft zurück. Rechteckige Prioritätsauren bleiben in einer Spalte. · [6a1e69e73] · [eb7dbc2b8] · [ec61f4851]
- **Korrektur** · Importierte Auren werden tatsächlich angewendet. Ganzflächige Listeneffekte leuchten wieder auf Gegnern. · [0057957d4] · [8b058e576]

### Nach Beta 9

- **Korrektur** · Feste Symbole folgen dem Tooltip-Anker. Klickbare Erinnerungen sowie Quadrate, Balken und Zahlen der Gruppen beachten die Tooltip-Einstellung. · [2cb6affce] · [30fc184a8]
- **Korrektur** · Dispel-Symbol und Ecke stehen auf ihrer gewählten Ebene. Klicks gehen durch Buffs des eigenen Partyframes hindurch. · [99f15c910] · [663a97174]
- **Korrektur** · Im Kampf angelegte Dispel-Anzeigen erhalten danach die richtige Form. Nach einem Phasenwechsel werden Ziel und Fokus auch ohne Gruppe neu gelesen. · [f53d247d0] · [3a7c40c93]
- **Korrektur** · Ein Zahlenindikator bleibt ohne Stapelziffern sichtbar. Der eigene Mythic-Raid-Schalter für Balken steuert seine Daueroptionen. · [49d6e0d84] · [201e60b9f]
- **Korrektur** · Alle Ränge von Tödliches Gift werden erkannt. Die Einzelsymbolprobe zeigt den zuletzt bearbeiteten Dispel-Typ. · [56b101225] · [1a391ff83]
- **Korrektur** · Die Vorschau zeigt das Leuchten des bearbeiteten Aurateils und aktualisiert sich beim Ziehen einer Rand- oder Schattenfarbe. · [3da8f2102] · [cf384bc63]
- **Korrektur** · Abgelehnte Sperrlisteneinträge bleiben samt Begründung im Eingabefeld. Ein bereits vorhandener Gruppenbuff wird beim Hinzufügen ausgewählt. · [f1e1113de] · [03152e42b]
- **Korrektur** · Zauber-Aliase werden vor dem Hinzufügen eigener Indikatoren aufgelöst. Geänderte Plätze aktualisieren sich, gesperrte Optionen bleiben abgedunkelt. · [f4d839495] · [0190e154b]
- **Korrektur** · Ein Boss-Reset erfasst alle zugehörigen Aurareihen und eigenen Container. · [1eb23db5c]

<a id="bereich-12"></a>
## 12. Buff-Erinnerungen und Waffenverzauberungen

### Bis Beta 9

- **Korrektur** · Entfernte Zauber und Verzauberungen hinterlassen keine Symbole. Nach der letzten deaktivierten Erinnerung endet die Überwachung. · [ed0e4df81] · [f360200d1] · [10e73a9bc]
- **Korrektur** · Die Plätze werden mit tatsächlich nutzbaren Zaubern gefüllt. Tooltip und Stapeltext folgen dem Container. Die Edit-Mode-Probe zeigt dieselbe Auswahl. · [f007b148f] · [293a3d4db] · [e9c8e3ad3]
- **Korrektur** · Abgewiesene Einträge lassen keinen Gegenstand zurück. Party-Erinnerungen funktionieren auch neben einem Raid. · [c3f7a4ce6] · [de1235e9d]
- **Korrektur** · Die Reihenfolge entspricht den echten Frames. Der Animationsschalter, die Größe und die Geometrie bleiben beim Ziehen erhalten. · [943ac7e93] · [a2f3df8bb] · [b6ff59982]
- **Korrektur** · Auf Forever zeigen Party und Raid ihre eigenen fehlenden Buffs. Nicht verfügbare Segen werden nicht mehr angefordert. · [f8441db7f] · [e97a821e7]

### Nach Beta 9

- **Korrektur** · Beim Betrachten eines anderen Profils bleiben die beobachteten Zauber des aktiven Profils erhalten. · [869589ccf]
- **Korrektur** · Ein Klick auf eine Öl-Erinnerung behandelt die gemeinte Waffe. · [50759d617]
- **Korrektur** · Der Verzauberungstimer liegt vor der ablaufenden Schattierung. Erinnerungssymbole übernehmen gemeinsamen Rand, Schatten und Skin. · [d19cda415] · [cb7c1ba25]

<a id="bereich-13"></a>
## 13. Zauberleisten, Kanalisierung und GCD

### Bis Beta 9

- **Neu** · Der hervorgehobene letzte Kanalisierungstick hat eine eigene Farbe. Die Vorschau übernimmt die eingestellte Markierung. · [440ad1536] · [62b18e024]
- **Neu** · Die freie GCD-Leiste steht in der Spielervorschau am tatsächlichen Bezugspunkt. Du kannst sie anklicken, ziehen oder schrittweise bewegen. Der Edit Mode übernimmt die Position. · [6c2f2e28b] · [a2834dcc4]
- **Korrektur** · Beim Übergang zwischen Kanal, normalem und sofortigem Zauber bleiben Grafik und Farbe dem richtigen Zauber zugeordnet. · [e82564306] · [d135fbbd1]
- **Korrektur** · Ablösen, erneutes Anhängen und Wechsel des Ankermodus verschieben die Spielerleiste nicht unbeabsichtigt, auch nahe dem Bildschirmrand. · [f81a2a375] · [2dc5f2c3c]
- **Korrektur** · Das Kopieren übernimmt automatische Maße, Symbolform, Leuchten und Textfarben. Bei Bindung an die Utility-Reihe bleiben beide Leisten an ihrem Ort. · [5d796c99b] · [e19eb8c8c]
- **Korrektur** · Nach erneutem Andocken bleibt die Bossleiste beim nächsten Import an ihrem Platz. Die Zeitgröße reagiert auf die gemeinsame Zauberschrift. · [f9dc6ac62] · [22ff16957]
- **Korrektur** · Nach Edit Mode läuft der Testzauber wieder. Positionsreset setzt die Leiste unter den Frame. Eine geänderte Höhe erhält die automatische Breite. · [e6cf9b73c] · [8e7b1a958] · [a7416a2ff]
- **Korrektur** · Nach Abschalten während eines aufgeladenen Zaubers kann die Spielerleiste wieder erscheinen. Späte Updates lassen sie nicht hängen. · [fe774d9f5] · [b88e8f55b] · [9018c6514]
- **Korrektur** · Ohne Einzelmodul bleiben GCD und MSUF-Timer aus. Blizzard behält Atem- und andere Timer. Boss- und Arena-Leisten werden dabei nicht dauerhaft auf „Hide“ gesetzt. · [acec95b5a] · [f240f4a78] · [3ea890c63]
- **Korrektur** · Farbreset stellt Latenzzone, geerbte Zauberzielfarbe und die Klassenfarbe der Spielerleiste wieder her. · [9a20592cc] · [e34b59336] · [5f2abc97a]
- **Korrektur** · Der GCD übernimmt kein altes Zaubersymbol. Nach einem normalen Zauber bleibt der anschließende Sofort-GCD trotz Ausblendanimation sichtbar, auch bei einem Sofort-Proc desselben Zaubers. · [8922ff224] · [f7a6bbe59] · [cea6a967b]
- **Korrektur** · Beendete oder ausgeschaltete Boss- und Arena-Leisten tauchen nicht verspätet auf. Im Test bleibt die Füllung sichtbar, danach endet der Test. · [401ed8511] · [acc269c3c] · [221948a4a]
- **Korrektur** · Die Zielzauberleiste erhält das richtige Reichweiten-Fading. Nach einem durch einen aufgeladenen Zauber abgebrochenen Kanal erscheint der GCD wieder. · [eb22d32ba] · [110786c83]
- **Korrektur** · Nach Reaktivierung werden bereits laufende Ziel- und Fokuszauber erkannt. Fortsetzungsereignisse verlieren keine erreichte Aufladestufe. · [b4fb601c0] · [c35ceb883]
- **Korrektur** · Eingegebene Positionen für Timer und freie GCD-Leiste stimmen. Eine an Utility gebundene Spielerleiste kehrt beim Reset zu 0/0 zurück. · [a22f9ae97] · [c504d640c]
- **Korrektur** · Späte Zauber-IDs, Stopps und Aufladeereignisse lassen normale und aufgeladene Zauber nicht festhängen oder dem falschen Vorgang zuordnen. · [82368a3e6] · [b99a9db1c] · [83a3a68fd]
- **Korrektur** · Kanäle behalten die Gesamtdauer bei vergangener und maximaler Zeit. Das Leuchten läuft neben dem Zeittext weiter. Lange Zauber behalten die vorgesehene Begrenzung. · [29e0f8a9b] · [7199c6fe5] · [5b4abf747]
- **Korrektur** · Laufende Zauber aktualisieren sich auch bei ausgeblendeter Benutzeroberfläche. · [bc72f4c09]
- **Korrektur** · Eine am Frame ausgerichtete Zauberleiste folgt geänderter Breite und Randstärke sofort. · [7d471d065] · [b6f5cfd59]
- **Korrektur** · Beim Spielerreset wird die eigene GCD-Farbe zurückgesetzt. Ein Castbar-Farbreset ändert keine unabhängigen Gameplay-Schalter. · [5d08a7041] · [e55d5c6c0]
- **Korrektur** · Die Zeit reserviert Platz für das ausgewählte Format. Eine nicht verfügbare GCD-Leiste vergrößert die Vorschau nicht. · [1dd033e00] · [b963595f5]
- **Korrektur** · Beim Wechsel des Anbieters kehren Blizzards Zauberleiste und Timer mit der vorgesehenen Deckkraft zurück, auch wenn sie zuvor transparent waren. · [6580e214f] · [849017008] · [70ba89417]
- **Korrektur** · Die GCD-Farbe stammt nicht mehr vom vorigen Zauber. Arena-Textfarben färben nur die Arenaleiste. · [b5b9c2ad3] · [804dd8dae]
- **Korrektur** · Beim Abbau von Khaz-Algar- und Midnight-Erz zeigt die Spielerleiste das Gegenstandssymbol. · [fca2ad6c6]
- **Neu** · Bei unterstützten Spielerkanälen richtet sich der Ton nach dem Zaubertakt. Dekorative Hilfslinien erzeugen keine zusätzlichen Töne. Bei Sühne zählt der erste Bolzen mit. · [62b18e024]

### Nach Beta 9

- **Korrektur** · Berufsfilter greifen auch bei einem laufenden Zauber. Die Blizzard-Spielerleiste wird nur für ihre eigene Einheit zurückgegeben. · [c5b5f746a] · [c31212a57]
- **Korrektur** · Abgeschaltete Castbars erzeugen keine Edit-Mode-Vorschau und keine Testzauber für Bosse oder Arena. · [1909eae24] · [eb83f2fe8]
- **Korrektur** · Ändert sich die Breitenquelle, passen sich Text und Grafik bei Spieler, Ziel und Fokus an. Bei automatischer Zauberschrift folgt die Zeit der gemeinsamen Größe. · [ddd7dab36] · [afec8dba1]
- **Korrektur** · Die Farbvorschau zeigt die Füllung bei nicht verfügbarem Interrupt für jede Leiste. Aufladestufen lassen sich auch bei geschützter Balkenhöhe zeichnen. · [c33425648] · [013259f60]

<a id="bereich-14"></a>
## 14. Unterbrechungen

### Bis Beta 9

- **Korrektur** · Schildhieb wird mit seinen Rängen auf Forever, Classic Era und TBC erkannt. · [5cf383d5b] · [c9d4df30d]
- **Korrektur** · Dämonologie-Hexenmeister mit Teufelsjäger erhalten ihre Unterbrechungsanzeige. Niedrige Ränge von Zaubersperre werden berücksichtigt. · [0f536b78c] · [06dfb7a0a]
- **Korrektur** · Ein unterbrochener Aufladezauber meldet die Unterbrechung an die Anzeigen. GCD und Rückmeldung erholen sich nach einem Abbruch. · [4bdacd3af] · [91104ed55]
- **Korrektur** · Der Timer bleibt bei kurz ausgeblendetem Fokus am Symbol. Ein inaktiver Fokus-Tracker beeinflusst die Bereitschaftsanzeige nicht. · [8da647409] · [b1bfa62c7]
- **Korrektur** · Auf unterstützten Client-Builds wird die Spieler-Unterbrechungszeit wieder genutzt. Ob eine Zeitprojektion möglich ist, hängt von den freigegebenen Spieldaten ab. · [84b301ea1]
- **Korrektur** · Auf TBC gilt Schild des Rächers nicht als bereiter Interrupt. Ohne eigenen Unterbrechungszauber entfällt die irreführende rote Anzeige. · [7be11a0e8] · [9a4422e42]
- **Korrektur** · Leisten verlieren alte Marker beim nächsten Zauber. Rangwechsel, Haltung und verlernte Fähigkeiten aktualisieren die Bereitschaft. Abgebrochene Kanäle räumen ihre Marker auf. · [5a0f832ea] · [864edfb93] · [cf981e809]
- **Korrektur** · Beim Wechsel eines Boss- oder Arenaplatzes übernimmt die Leiste den neuen Zauberzustand. Die Füllfarbe und der Fokus-Ersatzwert werden aktualisiert. · [325196978] · [71093d7f2]
- **Korrektur** · Auf 12.2 behält das geformte Fokussymbol seine Farbe für den ausgeblendeten Bereitschaftszustand. · [1429380d4]

### Bis und nach Beta 9

- **Korrektur** · Verschieben und Pfeilschritte am Fokus-Unterbrechungssymbol lassen sich rückgängig machen und wiederholen. Die Vorschau folgt. · [027462356] · [c9dc70ae0]

### Nach Beta 9

- **Korrektur** · Eine zweite, kürzer anzuzeigende Unterbrechung verschwindet zum eigenen Zeitpunkt. · [e91f994bd]
- **Korrektur** · Größe und Position der Bereitschaftsbox sind nur bei aktivem Box-Stil bedienbar. · [c886a5c11]
- **Korrektur** · Beim Reset einer Zauberleiste wird ihr Interrupt-Indikator mit zurückgesetzt. Der Bossreset schließt die vollständige Zielmarkierung ein. · [90e00a031] · [afd0586c6]
- **Korrektur** · Undo, Profilwechsel, gemeinsame Resets und Kampfübergänge aktualisieren gekoppelte Unterbrechungsanzeigen einschließlich angebundener Namensplaketten. · [a4f19857e] · [fbdfced38] · [b5746f9e9] · [46fb749e0]

<a id="bereich-15"></a>
## 15. Klassenressourcen, Mana und Zusatzleisten

### Bis Beta 9

- **Neu** · Am Zielframe kannst du eine zweite Ansicht deiner eigenen Klassenressource einblenden. Position und Größe stellst du separat ein. Die Anzeige funktioniert auch bei verborgenem Spielerframe. · [240552557]
- **Geändert** · Für eine zweite Ressourcenanzeige auf Namensplaketten gibt es eine Anbindung an Suite. Die Anzeige am Zielframe selbst gehört zu Core. · [240552557]
- **Geändert** · Die Spielervorschau beginnt mit der eigenen Klasse. Extra Health und Alternative Mana erscheinen nach Einstellung. Darstellung, Farben, Text, Platzierung, Sichtbarkeit und Klassendetails sind getrennt gruppiert. · [dce785802] · [457708b48]
- **Korrektur** · Abgelöste Power- und Klassenleisten folgen ihren echten Ankern in der Vorschau, auch bei geänderter Cooldown-Quelle oder -Größe. · [5520a7e9d] · [08fcff413]
- **Korrektur** · Freie Spielerleisten springen beim Import, Layoutwechsel, Wechsel der Klassenressource oder Ändern der UI-Skalierung nicht weg. · [2c1a10150] · [e200fc503] · [10ef41df9]
- **Korrektur** · Gelöschte Markierungen bleiben nach Formwechsel im Kampf weg. Ein unabhängiger Manapuls läuft auch bei verborgenem Spielerframe. · [b02eee276] · [f536d6374]
- **Korrektur** · Die freie Power-Leiste bleibt beim Einloggen am gespeicherten Platz. Nachträglich aktivierter stückweiser Verbrauch wird unterhalb der Leiste gezeichnet. · [3ae6510fd] · [858ca766b]
- **Korrektur** · Positionsreset setzt die Klassenleiste unter den Spieler oder über ihre Cooldowns. Reset der abgelösten Power-Leiste entfernt auch den eigenen Rand und die freie Position. · [3673f0106] · [ffcfc960d] · [172a103c9]
- **Korrektur** · Die Vorhersage für Astralmacht und Seelensplitter bleibt beim Zaubern sichtbar. Im Kampf erstmals benötigte Ressourcen erscheinen. Teilweise gefüllte Zerstörungs-Splitter zählen nicht als leer. · [984d31108] · [7964ebc45] · [ea5eb823b]
- **Korrektur** · Kriegerstapel erhalten beim Spezialisierungswechsel ihre Textur. Bären-Mana folgt dem Power-Balken. Eisenfell verschwindet nach dem Edit Mode. · [e3588f129] · [ededb363b] · [b45f2d7a0]
- **Korrektur** · Die HP-Leiste behält ihre von der Klassenressource abgeleitete Breite bei geändertem Maximum. Eine Positionsänderung erhält die automatische Ressourcenbreite. · [a7c346933] · [eec58dcb3]
- **Korrektur** · Die Breitenvorgabe eines abgelösten Balkens bleibt beim Bearbeiten eines Frames bestehen. Die abgelöste Spielerkugel wird über die Kugelgröße skaliert. · [e14de3754] · [cee7e6612]
- **Korrektur** · Ressourcen behalten die vorgesehene eckige Form bei schrägen Balken ohne Rundung. Kombopunkte, Splitter und Kriegerzähler verwenden gewählte Textfarben und Schatten. · [3e2ff92c1] · [0ce114e64] · [041852b29]
- **Korrektur** · Das Arkanfenster berechnet GCD und Warnung nach Tempowechseln neu. Eisenfell berücksichtigt geänderte Talente direkt in Bärengestalt. · [d00969918] · [f9a48f63c]
- **Korrektur** · Gleichgewichtsprognosen folgen der Füllrichtung. Astralmacht-Effekte landen nicht auf Mana. Nach Edit Mode aktualisiert sich Mana wieder. · [1d80742b4] · [47b6d647e] · [73762a1c4]
- **Korrektur** · Alternative Mana folgt Farbänderungen, Reset, Texturwahl und Füllrichtung. · [d4a19e05c] · [26cfbdfa2]
- **Korrektur** · „Tip of the Spear“ behält Stapel bei Layoutwechseln. Ebon Might übernimmt die Spieler-Schriftfarbe. Beim Verlassen einer Druidenform erscheint die Power-Leiste wieder. · [bb59aaec3] · [621b4370b] · [290dcb617]
- **Korrektur** · Größenregler entsprechen den darstellbaren Maßen. Extra Health bewegt sich im Verbund. Reset stellt den wirksamen Kombopunkt-Farbmodus wieder her. · [44f55d0a0] · [a485c9678] · [fa6dacb56]
- **Korrektur** · Sichtbarkeitswechsel erhalten die Ebenen der Ressourcen. Anzeigen folgen der aktiven Ressource. Stagger-Markierungen aktualisieren sich im Kampf und leere Segmente beachten die Deckkraft. · [a69a53ffc] · [056df6457] · [14520270e]
- **Korrektur** · Ziel und Fokus reagieren auf Undo der gemeinsamen Breite, Quick Setup und Reset. Auch „Power text“ wird mit zurückgesetzt. · [955876306] · [d448dc39e] · [0281c6644]
- **Korrektur** · Klassenressourcen können bei angehängtem Frame im Kampf ein- und ausblenden. Der Manatick nutzt die gewählte Leuchtstärke auch beim Verblassen. · [d731193bb] · [550f8989d] · [bb3dbaeb5]
- **Korrektur** · Freie Leisten aktualisieren sich beim Skalieren. Der Zieltext nutzt die richtige Schriftgröße. Abschalten der Klassenleiste verbirgt die Kostenmarker. · [466fc0f69] · [cd5b1ccc8] · [4ad58760d]
- **Korrektur** · Abgelöster Powertext folgt seinem Balken. Extra Health liest die aktuellen Spieler-Textplätze und prüft die Voraussetzungen der eigenen Leiste. · [8c5cbc933] · [e989096ff] · [8a165035e]
- **Korrektur** · Breitenänderungen bleiben im Verlauf. Ziehen wird im Kampf begrenzt. Feine Versätze bleiben nach Maßstabsänderungen erhalten. · [fce6f816f] · [02ffdffcf]
- **Korrektur** · Ebon Might beachtet die Füllrichtung und holt verschobene Geometrieänderungen nach. Außerhalb des Kampfs verborgene Manamarker bleiben unsichtbar. · [91e26cabc] · [4e1e2d500]
- **Korrektur** · Markierungsregler und Größenanzeige folgen der letzten Änderung. · [cfea7ae29]

### Nach Beta 9

- **Korrektur** · Die Seelensplitter-Prognose überlebt einen Layoutwechsel während des Zauberns. Steigt das Manamaximum wieder, kehrt die letzte Markierung zurück. · [f6e9ad480] · [5a35983f5]
- **Korrektur** · Wirbelwind und Weitreichende Stöße verwenden die Ressourcen-Textebene. Hintergrundfarben aktualisieren sich sofort. Ein neues Textformat gilt auch während Essenz nachlädt. · [3ef8cec66] · [1215351ce] · [1809a3a97]
- **Korrektur** · Alternative Mana zeigt Markierungen, absolute Manawerte und Effekte in der Vorschau. Die Sichtbarkeit passt zur aktiven Ressource. · [2bd7380fd] · [87bef5815] · [57c8c8d1e]
- **Korrektur** · Das Zurücksetzen der Segmentfarben stellt den Standardmodus her. Unwirksame Segment- und Vollfarben der einzelnen Wirbelwindleiste sind gesperrt. · [e68d6e7f2] · [9a3a9f3e2]
- **Korrektur** · Beim Zurückkopieren gilt die sichtbare Höhe der Klassenleiste. Nach dem Verschieben erhält eine unabhängige Textebene ihren Platz zurück. · [886df33b7] · [4745c2d73]
- **Korrektur** · Die letzte Ressourcenmarkierung erscheint wieder, wenn das Maximum steigt. · [d680a0ea8]
- **Korrektur** · „Maelstrom Power“ färbt die Elementarschamanen-Leiste. Der wirkungslose Eintrag für Astralmacht wurde aus den Klassenressourcenfarben entfernt. · [a194ef188] · [b7adefd5e]

<a id="bereich-16"></a>
## 16. Arena, Bosse und PvP

### Bis Beta 9

- **Korrektur** · Gemeinsame Farb-Resets beziehen Arenaframes ein. Gegnerereignisse verändern die eingestellte HP-Deckkraft der Boss- und Arenaproben nicht. · [e2e8e7b54] · [bbce144d9]
- **Korrektur** · Beim Abschalten der Einzelrahmen enden auch Arena- und Schmuckstückanzeigen. Classic-Clients zeigen die passenden PvP- und Seltenheitsbilder. · [6f22d2146] · [58c2e07f0]

### Nach Beta 9

- **Korrektur** · Neue Arenaframes beginnen frei auf dem Bildschirm. Auch auf Breitbildschirmen überdecken sich die Zeilen nicht. · [8f9a9b1d8] · [939b49729]
- **Korrektur** · Die Spezialisierung steht in der Vorbereitung auf einem eigenen Textplatz. Beim Start übernimmt der echte Gegnername, sofern die Namensanzeige aktiv ist. · [031789922] · [490f308d8] · [cdc184e4a]
- **Korrektur** · Ausrichtung und Farbe der Vorbereitungsbeschriftung folgen dem Namenslayout, auch bei wiederverwendeten Textfeldern. · [a61d16a3b] · [752d7ea32] · [4e3c02f56]
- **Korrektur** · Nach Aktivierung durch eine Variante oder verzögertem Erstellen erscheint die Vorbereitung für die aktiven Plätze. Losgelöste Plätze bleiben außen vor. · [9dda702bf] · [b81f4f538] · [c4c16a491]
- **Korrektur** · Nach aufgeschobenen oder abgelehnten Profilwechseln und unterbrochenem Aufbau können aktive Frames wieder vollständig erscheinen. · [84dc81e91] · [c2d64bd55] · [072a9be87]
- **Korrektur** · Beim Deaktivieren verschwinden Tarnungs-Overlays. Ausstehende Vorbereitungs- und Castbar-Anzeigen bleiben nicht zurück. · [6c1f1bbd2] · [c728b6d7b]
- **Korrektur** · Die volle Beispielgesundheit bleibt bis zu echten Gegnerdaten stehen. Anschließend gilt die tatsächliche HP-Skala. · [ee8c2bb4b] · [b8da38622]

<a id="bereich-17"></a>
## 17. Kopieren, Zurücksetzen und Verlauf

### Bis Beta 9

- **Neu** · Kopiere einzelne kompatible Einstellungen in beide Richtungen. Aussehen, Abmessungen und Position lassen sich getrennt auswählen. · [410e0d05b] · [460db72b5] · [5bbd8ff57]
- **Neu** · Vor dem Übernehmen siehst du bisherige und neue Maße, Schriftgrößen und Ausnahmen. Die Zielauswahl berücksichtigt passende Klassenressourcen und Swing-Timer. · [753dd24dd] · [fd8a2013c]
- **Neu** · Du kannst einen Teil, einen Frame oder eine Gruppe zurücksetzen. Beim Frame lässt sich die zugehörige Zauberleiste einbeziehen. Ein Seitenwechsel verwirft veraltete Rückfragen. · [a57ece9e2] · [12a157eea] · [1601c6bfa]
- **Neu** · Undo und Redo zeigen frühere und neue Werte und bleiben beim Schließen und Wiederöffnen des Menüs verfügbar. Profilwechsel und Reload begrenzen diesen Verlauf. · [d7242850d] · [2800379fa]
- **Neu** · Beim Verwerfen einer Edit-Mode-Sitzung werden teilnehmende Elemente anderer Addons mit zurückgesetzt. · [2800379fa]
- **Korrektur** · Reset erfasst auch Schalter und Auswahlen, für die das alte Profil nie einen eigenen Wert gespeichert hatte. · [4a2798700] · [db55c5415] · [322cdba84]
- **Korrektur** · Nach zweimaligem Umschalten bleiben keine unbeabsichtigten Einzelwerte zurück. Bereits bewusst gesetzte Ausnahmen überstehen einen Profilwechsel. · [cc7d489f4] · [8238ac67f]
- **Korrektur** · Gruppenschritte gehören zum sichtbaren Gruppentyp. Eine gemeinsame Raidmanager-Änderung lässt sich in einem Schritt für alle Gruppen zurücknehmen. · [cad518418] · [9c1541cd7]
- **Korrektur** · Abgelehntes Löschen oder Zurücksetzen bewahrt Undo und Redo. Ein abgelehnter Reset wird gemeldet. · [19ae20799] · [0f4dc5ebd]
- **Korrektur** · „All frames“ zeigt geerbte Textgrößen und Symbolanker. Undo einer gemeinsamen HP-Unterteilung stellt auch die Gruppendarstellung wieder her. · [e9607e71c] · [7e0355af2]
- **Korrektur** · Offene Größenfelder, Ankerlisten und die Bestätigung von /msuf reset gelten nicht versehentlich für ein später ausgewähltes Profil. · [7e021498f] · [9ad8f6ea0]
- **Korrektur** · Beim Kopieren bleiben geerbte Prioritäts-Texturen und die Quelle einer gemeinsamen Power-Breite erhalten. · [0defad36e] · [4dc1cacdd]
- **Korrektur** · Schriftreset und Undo aktualisieren auch Klassenressourcen und angebundene Namensplaketten. · [58f1c338f] · [f5bad632c]
- **Korrektur** · Undo schaltet kein unabhängiges Modul an und versetzt den Minimapknopf nicht. Mouseover folgt dem Verlauf. Offene Farbwähler und gehaltene Regler vermischen keine Schritte. · [3055d67d7] · [c6f91b31a] · [934419e6c]
- **Korrektur** · Der Fokusreset nimmt Symbol und Castbar gemeinsam zurück. Ein wieder aktivierter Timer startet. Power-Rand und zugehörige Kontur werden gemeinsam rückgängig gemacht. · [166def3fd] · [07258a19b] · [b05fb2e24]
- **Korrektur** · Unveränderte X/Y-Felder erzeugen keinen Eintrag und löschen Redo nicht. Ein Klick auf eine Einstellungsaktion erzeugt seinen eigenen Schritt. · [db30e0329] · [a0d81514b]
- **Korrektur** · Der Positionsreset kennt die Standardorte von Zielressource und Begleiter-Zieltext. Ein Schriftreset zeichnet alle betroffenen Frames neu. · [d877ea4f1] · [c99746834]
- **Korrektur** · Beim Wechsel eines Profils werden veraltete Entwürfe verworfen. Rücknahme gemeinsamer Balkenwerte und ältere Raid-Vorgaben für Verläufe und Füllung werden wieder sichtbar. · [8bef29af7] · [74e8f4a94] · [671e37abe]
- **Korrektur** · „Reset selected“ gibt dem Statussymbol Maße und Position zurück. Kopieren erhält nicht ausgewählte Zielmaße und freie Platzierung. · [6d05207e5] · [6c78699ec]
- **Korrektur** · In Rückfragen und Änderungslisten stehen echte Änderungen. Verwerfen schreibt keine unberührte Minimap-Drehung. · [c0e18baf1] · [507ed837e] · [1ed52f04c]

### Nach Beta 9

- **Korrektur** · Beim Kopieren bleibt die Randdicke ausgeschalteter freier Spielerleisten erhalten. Auch ältere Power-Textfarben lassen sich kopieren und zurücksetzen. · [0bcceda40] · [370fb6434]
- **Korrektur** · Vorübergehende Gruppenauswahlen und die Initialisierung eines Stils füllen den Undo-Verlauf nicht mehr. · [7ce2083f6]

<a id="bereich-18"></a>
## 18. Profile, Import, Varianten und Wiederherstellung

### Bis Beta 9

- **Neu** · Allgemeine und charakterspezifische Makros lassen sich getrennt zur Übertragung auswählen. Der Import fragt nach, überspringt vorhandene Namen und meldet hinzugefügte und übersprungene Einträge. · [e8c9f2399]
- **Neu** · „Macros only“ überträgt Makros auch ohne Frame-Profil. Ohne angekreuzte Kategorie umfasst dieser Export beide Makro-Reiter. Für unterstützte Suite-Leisten gibt es außerdem „Key bindings only“. · [e8c9f2399]
- **Neu** · Bei verfügbaren Suite-Aktionsleisten können Tastenbelegungen in Suite-Profilen und Aktionsleistenübertragungen mitreisen. Vor dem Ändern der Belegung erscheint eine Rückfrage. · [e8c9f2399]
- **Neu** · Bei langen Profiltexten erscheint ein Fortschritt. Die Eingabe wird in kleineren Blöcken verarbeitet. · [ef8ecd754] · [23986c78a] · [d48f1a1b0]
- **Korrektur** · Beim Wechsel bleiben keine veralteten Varianten ausgewählt. „Save conditions“ bewahrt zwischenzeitliche Werte. Listen zu Abweichungen und Synchronisation sind beim Wiederöffnen aktuell. · [4d793717e] · [0fce93a25] · [ebd25db79]
- **Korrektur** · Bei Teilübertragung steht die Art des Exports dabei. Ist das gespeicherte Suite-Format nicht verfügbar, bleibt der vollständige Profilexport möglich. · [373e3ec33] · [1df7a2ed8]
- **Korrektur** · Import und Reparatur erhalten manuelle Breiten. Positionsreset und eigene Positionen je Raidgröße passen zur Bildschirmhöhe. · [801aa1e7f] · [3cdebb020] · [e2137ecb1]
- **Korrektur** · Ein Reset, die Rückkehr zu einer gesicherten Version oder ein geprüfter Import eines verknüpften Profils überschreibt keine fremden gemeinsamen Suite-Einstellungen. · [d7ed871ea] · [658b6c118]
- **Korrektur** · Die Importprüfung berücksichtigt Namensplakettentexte und Schriftgestaltung. Wiederherstellungspunkte erfassen angebundene Suite-Werte. Die Typografie wird nicht zu einer eigenen Profilvariante. · [e54408f26] · [43cdc0bee]
- **Korrektur** · Undo des Quick-Setup-Ergebnisses schreibt weder in ein anderes Profil noch während eines Kampfes. · [1f81f15e4]
- **Korrektur** · Nach einem neuen eingefügten Text erscheint die Prüfung erneut. Würde der Import nicht in einen Wiederherstellungspunkt passen, wird er abgelehnt. · [8d5e5c624] · [a8493e64d]
- **Korrektur** · Bei „Old profile is from Retail“ werden beschädigte Texte abgewiesen. Forever-Profile mit einer Begleiteraura lassen sich damit wieder importieren. · [0b48b5dbf] · [552e174ae]
- **Korrektur** · Auch lange Mailvorlagen und Stichwortlisten werden synchronisiert. Das Öffnen eines verknüpften Profils schreibt keine Suite-Standardwerte über andere Profile. · [815f8d8b2] · [2cb65bb6f]
- **Korrektur** · Eine fehlgeschlagene Aufzeichnung einer Bildschirmvariante hinterlässt keine leere Variante. Abgelehnte Resets behalten die aktive Variante. Hilfslinien und Animation der Ressourcenvorschau bleiben profilspezifisch. · [4bccb9f6d] · [47db99035] · [79ed01d9c]
- **Korrektur** · Nach einer Variantenaufnahme werden zurückgestellte Spezialisierungswechsel berücksichtigt. Ausrüstungsprioritäten greifen nach dem Kampf. Kopierte Module hinterlassen keine alten Listenenden. · [20839e10d] · [956648293] · [a11fa9d9e]
- **Korrektur** · Große alte Sicherungen bleiben beim Löschen und Wiederherstellen erhalten. Beschädigte Einträge werden nicht exportiert oder wiederhergestellt. Gekürzte Namen behalten vollständige Sonderzeichen. · [65d45d45b] · [6dbdf8ab8] · [4acdd6c9e]
- **Korrektur** · Ein abgewiesenes Profil einer neueren Version wird vor einer Umwandlung unverändert zur Wiederherstellung gesichert. · [7ac2ca64d] · [799d085fa]
- **Korrektur** · Auch bei einem Wechsel außerhalb des Menüs bleiben inaktive Statuswerte und die Geometrie von Varianten erhalten. · [7ee910f2b] · [54203b8ad]
- **Korrektur** · Bildschirmvarianten unterscheiden physische Bildschirmbreiten. Positionen bleiben über Auflösungs- und Profilwechsel konsistent. Leere Farbausnahmen werden entfernt. · [636616d9d] · [6f0e6250e] · [e38b2bf96]
- **Korrektur** · Synchronisation erhält Modul- und Variantenänderungen. Ein selektiver Import lässt fremde Balkentexturen und geerbte Namensfarben bei geänderter Kürzung unangetastet. · [454f6dc70] · [5aea68b14] · [868e244aa]
- **Korrektur** · Wird ein Wechsel abgelehnt, bleiben bisherige Auswahl, Bindungen, Verlauf und aktive Module erhalten. Eine abgewiesene Wiederherstellung verbraucht keinen Sicherungspunkt. · [85f738398] · [0e4b528ea] · [79f940050]
- **Korrektur** · Vor Annahme eines Imports werden keine vorläufigen Werkseinstellungen sichtbar angewendet. Importierte Farben und Auren werden im aktiven Profil berücksichtigt. · [2a4949c86] · [ea78ba06f]
- **Korrektur** · Neu umgewandelte Varianten bleiben schon bei der ersten gemeinsamen Änderung und beim Kopieren inaktiver Profile erhalten. · [508a93e2a] · [878bf167e] · [afd28c009]

### Bis und nach Beta 9

- **Korrektur** · „Keep positions“ schützt auch Ausrichtung und Ursprung der Cooldowns, alle Cooldown-Leisten, beide Ankerpunkte, Andockseite und Befestigung. · [ef8d8e382] · [b207d10a5] · [3ee3a0c77]

### Nach Beta 9

- **Korrektur** · Die Einzelauswahl bezieht sich auf eine sichtbare gefilterte Importzeile. Das Übernehmen der Zielzauberleiste wird nur angeboten, wenn es etwas ändert. · [2b5ab6956] · [bc192581d]
- **Korrektur** · Eine aktive Variante erhält geerbte Aura-Tooltips. Speichern bewahrt unberührte eigene Suite-Werte und Resets. · [490afede2] · [61fa12b08]
- **Korrektur** · Nach Profilwechsel oder Ersetzen eines gleichnamigen Profils ist eine neue Bestätigung nötig. · [af430eb9d] · [955fab965]
- **Korrektur** · Die Knöpfe für Wiederherstellungspunkte haben Platz unter ihrer Beschriftung. Eine geschlossene Importprüfung hinterlässt keine Lücke. · [0537732cc] · [ee802b320]
- **Korrektur** · In der Prüfung sind alle Änderungen erreichbar. Abgeleitete Werte stehen bei ihrer steuernden Option. Entwürfe bleiben erhalten und eine leere Auswahl wird nicht angewendet. · [e7c77c34d] · [e704655e7]
- **Korrektur** · Kopien auf demselben Account behalten Varianten. Varianten-Sicherungen erhalten die ursprünglichen Schalter der Castbars. · [d07ff74a8] · [0ccde741e]
- **Korrektur** · Das empfangende Modul prüft ausgewählte Werte vor dem Speichern. Eigene Schriftstile, Frame-Ausnahmen und Forever-Swingtimer-Konturen bleiben erhalten. · [4df612cad] · [bf256e1f5] · [f799a3909]
- **Korrektur** · Die Importprüfung verdrängt keine offenen Editoren. Danach erscheinen Varianten und übrige Profilwerkzeuge wieder am richtigen Platz. · [ffd2429f9] · [e08298e15]

<a id="bereich-19"></a>
## 19. Gameplay, Tooltips und andere Addons

### Bis Beta 9

- **Korrektur** · Auf Retail 12.2 nutzt MSUF eine eigene Tooltip-Anzeige für Einheiten. Auf Classic und bei Erinnerungen werden Tooltips beim Verlassen oder Ausblenden freigegeben. · [98ab8c2e1] · [975d28cfc] · [e5ebd83b7]
- **Korrektur** · Beim gleichzeitigen Ausblenden von Blizzard-Frames durch andere Addons werden widersprüchliche Eingriffe vermieden. Bewegungen warten auf das Ende von Blizzards Edit Mode. · [67a6ecfe6]
- **Korrektur** · Auch ein zunächst unsichtbarer Cooldown-Anker wird berücksichtigt. Angeheftete Frames richten sich nach Änderungen der Quelle und der Framehöhe neu aus. · [08fcff413] · [8461be48b] · [9f5b4ee7b]
- **Korrektur** · Bei abgeschalteten Einzelrahmen entfällt die Cooldown-Frage. Ein Klick auf den Ankerhinweis beim Login öffnet die Einstellung sofort. · [28ee60360] · [a2355b1f4]
- **Korrektur** · Das Fadenkreuz übernimmt neue Farben direkt, bietet darstellbare Maße an und behält „außer Reichweite“ bei. Zauberänderungen eines bestimmten Bereichs überschreiben nicht die allgemeine Wahl. · [ff0b2b08a] · [937784bf2] · [f72c0aa17] · [293f8473e]
- **Korrektur** · Die Totemprobe verschwindet mit dem Hilfsmodul. Beim Ziehen gilt ihr sichtbarer Maßstab. Der gesamte einstellbare Größenbereich funktioniert. · [cd37d24e3] · [4578d5fd7] · [fd49cad10] · [ef028d513]
- **Korrektur** · Die Totem-Schaltfläche zeigt die aktuelle Aktion. Kampfhinweise bleiben sichtbar und lassen Klicks durch. Der Ruckelmonitor berücksichtigt eine dauerhaft niedrigere Bildrate. · [36013dd65] · [aad8cd479] · [9e711e51e]
- **Korrektur** · Die Kontrollverlustanzeige behält ihre Skalierung nach Profil- und Skinwechsel. Raidmanager, Prioritätskürzel und Ankerauswahl bleiben bei zugriffsgeschützten Symbolen bedienbar. · [0a585cb02] · [d414f45c7]
- **Korrektur** · Die Nahkampfauswahl bleibt pro Talentgruppe getrennt. Ober- und unterhalb der Cooldowns befestigte Frames folgen der neuen Spieler- oder Zielhöhe. · [5a940d199] · [ef45721fe]
- **Korrektur** · Die Taste zum Festlegen oder Abbrechen eines Hover-Kürzels löst nicht zugleich die Spielaktion aus und schließt nicht versehentlich das Menü. · [60fb09f80]

### Nach Beta 9

- **Neu** · Mit „In combat only while holding a key“ erscheinen Einheitentooltips außerhalb des Kampfs normal und im Kampf nur mit Alt, Strg oder Umschalt. Das ergänzt die schon vorhandene generelle Tastenpflicht. · [191cc4373]
- **Korrektur** · Beim Forever-Brückenaddon entfällt die unpassende Nachfrage zu ArcUI. · [67da13fd7]
- **Korrektur** · Die Fadenkreuzvorschau zeigt die gewählte Farbe. Die Totemprobe steht am echten Platz und folgt dem Frame-Maßstab. · [4d0f00114] · [ba19896b8]
- **Korrektur** · /msuf absorb aktualisiert auch die Gruppenframes sofort. · [495536392]
- **Korrektur** · Bei externer Positionierung bleibt der Tooltip dem auslösenden Frame zugeordnet. · [1189b745d]

<a id="bereich-20"></a>
## 20. Classic, Forever, Swing-Timer und Controller

### Bis Beta 9

- **Korrektur** · Auf Forever wird die Zielreichweite beim Loslaufen und Anhalten aktualisiert. Eine Aktualisierung der Swing-Leisten beendet die Prüfung nicht. · [2eadc4b9b]
- **Geändert** · Im Swing-Timer öffnet oder schließt ein Rechtsklick auf die Vorschau die Ebenensteuerung. Die Zoomknöpfe bieten Platz für übersetzte Texte. · [d5486f4dd] · [2c7ccdca5]
- **Korrektur** · Auf Forever 1.60.2 lädt MSUF mit aktivierter Versionsprüfung. Controller-Hinweise zeigen Symbole, und zugewiesene Tasten erreichen die Einheitenmenüs. · [a64d5764c] · [c8e6be653] · [72d4873ea]
- **Korrektur** · Auf Classic zeigt „Bar Only“ nur den Dauerbalken. Die Aura-Probe übernimmt die Grenze für Zehntelsekunden. Purge ist mit der standardmäßigen Reihenfolge sichtbar. · [9c66af10c] · [93163397b] · [28f0c6d56]
- **Korrektur** · Der Controller öffnet und schließt Positionsfenster für Prioritätsframes, Kampftimer und Kampfbeginn oder -ende. Deaktivieren der Gamepad-UI schließt den Ankerwähler. · [1fd3b1b56] · [49f379125]
- **Korrektur** · Ein reiner Zahlenwert für die Haupthand reagiert nicht auf unsichtbare vorgemerkte Angriffe. Ein beschädigter Speicherwert stoppt die Swing-Leisten nicht. · [df5e03e10] · [08e51fff2]
- **Korrektur** · /msufgp off stellt die vorherigen Prognoseaktualisierungen wieder her. Konfligierende Lean-Modi werden abgewiesen. · [d0ce7c5f7] · [6a8b5a47e]
- **Korrektur** · Classic-Indikatoren nur für den Frame erzeugen keine Symbole. Beim Verlassen der Zahlendarstellung verschwinden alte Stapelziffern. Dispel aus lässt Purge aktiv. · [e351d155e] · [82b086560] · [d99e36557]
- **Korrektur** · Der Controller kann das gewählte Element direkt öffnen, Dialoge beantworten und ins Menü zurückkehren. · [a1dfa75a6] · [ce5c4cd58]
- **Korrektur** · Geschützte Blizzard-Ziele blockieren die Gamepad-Ankerauswahl nicht. Gleichnamige Tastatur- und Gamepad-Layouts bleiben getrennt. Die Werksreset-Abfrage bleibt bis zum Reload bestehen. · [9ff16b8dd] · [a52abe58e] · [54cd11ca1]
- **Korrektur** · Auf Classic bleibt der Tooltip am tatsächlich berührten Symbol. Detailangaben und geerbte Timerfarben werden aktualisiert. · [fb9b07cd8] · [236d79ea7]
- **Korrektur** · Auf Forever werden Ränge von Springflut auch auf Begleitern erkannt. Classic-Gruppenproben verwenden ihre passenden Indikatorreihen. · [01995ec13] · [3baf0848b]
- **Korrektur** · Auf Classic markiert „Dispellable by group“ keine Schwächungen, die deine Gruppe nicht entfernen kann. · [1efffeb0b]
- **Korrektur** · Der Forever-Spielertooltip nennt die Klasse nur einmal. Classic-Countdowns und Dauerbalken übernehmen die Standardschriftfarbe und reagieren auch während der Laufzeit auf Farbänderungen. · [d17314f2a] · [fe81ac0a1] · [653e7b69e]

### Nach Beta 9

- **Korrektur** · Auf Classic bleiben am Porträt platzierte Auren dort, wenn das Porträt selbst ausgeschaltet ist. · [ee91b7ed8]
- **Korrektur** · Titel passen in schmale und senkrechte Swing-Leisten. Zweizeilige Stilnamen überdecken keine Knöpfe. Ein Schriftwechsel erhält die Farbe vorgemerkter Angriffe. · [976b24d84] · [1414cfc4c] · [0da363e8e]

<a id="bereich-21"></a>
## 21. Sprachen und letzte Details

### Bis Beta 9

- **Geändert** · Die zwölf Sprachkataloge wurden für Editor, Suche, Anker, Ressourcen, Balken, Dispel, Filter, Farbverläufe, Befehle und Wiederherstellung aktualisiert. · [7621b4026] · [c1ebd26d2] · [8c43f8108] · [e68514aab] · [2d5509e84]
- **Korrektur** · Übersetzungen für Menüdeckkraft, „My dots“, Waffen und Ziele wurden ergänzt. Die Warnung zur Deckkraft passt zum Farbwähler. · [1802adec0] · [0cbd9d6b2] · [408904226]
- **Korrektur** · Bei nicht verfügbarer gespeicherter Sprache wechseln auch Laufzeittexte und Tastenbeschriftungen. Suchtreffer verwenden schon vor dem ersten Seitenbesuch die Übersetzung. · [ab83c57fd] · [ad0cf33b5]

### Nach Beta 9

- **Korrektur** · Die umbenannten Edit-Mode-Texte, Profilnamen, Kopier- und Umbenennungsmeldungen, Kacheln, Ebenenübersicht und Vorschauleiste sind übersetzt. · [c6bf8305a] · [134ac9d6f] · [b148e0af8]
- **Korrektur** · Neue Bezeichnungen für Klassenressourcen, Castbars und Auren sowie Suchüberschriften, Aktionstreffer und Hilfefragen sind lokalisiert. · [970d304a6] · [2bcb30d61] · [1bbffa2d4]
- **Korrektur** · Im Italienischen bezeichnet „Clear“ das Leeren eines Felds. Weitere Korrekturen betreffen Menüs, Meldungen und Wiederherstellung. · [4b4ef12d6] · [b20fcf5c3] · [094c890ac]
- **Korrektur** · Die Beschreibung des vollständigen Boss-Resets und die Kurzbeschriftung für eingehende Begleiterheilung sind übersetzt. · [5c672c158] · [73b634b74]
- **Korrektur** · Die gemeinsame Castbar-Vorschau zeigt übersetzte Beispielzauber. · [c41b67627]
- **Korrektur** · Das Dashboard zeigt den an das Fenster angepassten Zoom und behält die von dir gewählte Skalierung. · [0fb292822]

<a id="bereich-22"></a>
## 22. Befehle, Meldungen und Tastenkürzel

### Bis Beta 9

- **Geändert** · Die Begrüßung nennt Version, Website und je nach Situation den Weg zu „Move & resize“. Der Update-Hinweis nennt installierte und gemeldete Version sowie die üblichen Bezugsquellen. · [f07712642] · [1716921b2]
- **Geändert** · /msuf help gruppiert Spielerbefehle und verweist bei geladener Suite auf /msuite help. /msuf help all sammelt Entwicklerbefehle in einem eigenen Abschnitt. · [f07712642]
- **Geändert** · Beim Speichern unter einem vergebenen Profilnamen nennt MSUF den passenden Ladebefehl. Die Profilliste erklärt, wie man lädt oder unter neuem Namen speichert. · [f07712642]
- **Geändert** · /msuf recovery list nennt den belegten Sicherungsspeicher. Vor dem Löschen einer einzelnen oder aller Sicherungen fragt MSUF nach einer Bestätigung für genau diese Auswahl. · [f07712642]
- **Geändert** · Der Ruckelmonitor nennt die auffällige und die typische Framezeit und verweist auf /msuf stutter report. Er unterscheidet gemessene MSUF- oder Suite-Arbeit von einem Frame ohne solche Messwerte. · [f07712642]
- **Geändert** · Spielmenü und Minimap verwenden den gemeinsamen Menüstart. Der Tooltip erklärt Linksklick, Rechtsklick und Umschalt-Klick. Tastenbelegungen stehen in der lokalisierten MSUF-Kategorie. · [f07712642] · [de9049a82]
- **Geändert** · Anonyme Nutzungsdaten an Wago sind standardmäßig aus. Ein früher automatisch gesetzter Ein-Wert ohne gespeicherte Entscheidung wird beim Login abgeschaltet. Aktivieren kannst du die Funktion im Menü oder über /msuf analytics on. · [f07712642]
- **Geändert** · Die Schalter für Versionshinweise und anonyme Nutzungsdaten benennen ihren Zweck und bei den Nutzungsdaten Wago als Empfänger. · [f07712642]
- **Korrektur** · Bei geöffnetem Editor werden Änderungen von /msuf reset und /msuf absorb auch in der Teileliste angezeigt. · [a0afa4c9f]

### Bis und nach Beta 9

- **Geändert** · Für /msuf reset, /msuf default, /msuf fullreset und die Backup-Wiederherstellung gilt ein Bestätigungsfenster von 30 Sekunden. Auch das Löschen eines Profils erfordert eine Bestätigung. · [f07712642] · [9ad8f6ea0] · [955fab965]

<a id="bereich-23"></a>
## 23. Weitere Detailkorrekturen im Editor

### Bis Beta 9

- **Korrektur** · Die Klassenfarbe des Begleiters, der Hinweis zur Zielkontur in Gruppen und der Direktweg zu eigenen Gruppenzaubern sind wieder erreichbar. · [44633885b] · [dad0a4980] · [d1b79d294]
- **Korrektur** · Ein Vorschaugriff öffnet den gewählten Statusindikator. Zauberindikatoren zeigen beim ersten Aufruf den richtigen Zustand und keine fremden Reihenverknüpfungen. · [b5e46e5c9] · [23a6ea083] · [25d193689]
- **Korrektur** · Segmentknöpfe, Einrückungen und Scrollbalken passen in die Zeilen. Lange verlinkte Begründungen werden umgebrochen. · [808083d0f] · [ddc2252b9] · [3e427c02b]
- **Korrektur** · Nach dem Einschalten verschwindet der Aus-Hinweis. Beim Verlassen eines Teils enden auch Vorschauen weggescrollter Zeilen. Der Edit Mode nennt die Pfeiltasten im Hinweis. · [d89a1e3a2] · [b41cb71ca] · [9e74de66c]
- **Korrektur** · „Animate“ ist in der Einzelvorschau neben „Snap“ erreichbar. · [c83c329c8] · [a948e248b]
- **Korrektur** · Nach erneutem Einblenden gehören Gruppen-Aurareihen wieder zum richtigen Frame. Swing-Timer zeigen gespeicherte Farben und die Farbsuche führt zum richtigen Ziel. · [023afa0a0] · [34300a860]
- **Korrektur** · Eigene Namenseinstellungen stehen über ihrem Reset-Link. Der Hinweis auf „All frames“ verdeckt nicht die erste Zeile des Ankerrasters. · [b3f3e21c3] · [d8bb72859]
- **Korrektur** · Der Test für verlorenes Maximalleben aktualisiert sich sofort. Eigene Porträt-Sichtbarkeit ist nach Frame erkennbar. Verschieben und Skalieren bleiben beim Seitenwechsel erreichbar. · [be90f8740] · [d0311b6a4] · [7d335f632]
- **Korrektur** · Die Hinweise zu globaler Schrift, Deckkraft und Motion führen genauer zum Ziel. Alte Gruppenprofile zeigen in der Effektliste den tatsächlich abgespielten Heil- und Schadensstil. · [3f3c36c9a] · [5d28da63d]
- **Korrektur** · Die Breite eines Zauberindikators entspricht der gezeichneten Breite. Beim Verschieben eines Reglers bleibt die eigene Indikatorebene erhalten. · [43671fdf2] · [7f82e85c8]
- **Korrektur** · Deaktivierte Einzelrahmen bleiben bei Zonenwechsel, Menüänderung und Motion bis zum erneuten Start aus. · [fc9164f97] · [951baffff]
- **Korrektur** · Eigene Breitenregler beginnen beim geerbten Maß. Die Gesamtpalette respektiert gesperrte Power-Deckkraft und bietet bei feindlichen Zielen die Gegnerfarbe an. · [3aa19e6f5] · [43ef72f2d] · [2dc771697]
- **Korrektur** · Farbfelder können beschädigte Segmentfarben wieder setzen. Die zusätzliche Gesundheitsleiste folgt dem bearbeiteten Profilentwurf. · [7437423f0] · [c12ba17f1]
- **Korrektur** · Nach dem Schließen des Menüs werden Fokus und Vorschau wieder aktualisiert. Alte Testzustände und die Tastatursteuerung der Fokusprobe bleiben nicht aktiv. · [049dabf29] · [397c35fc5] · [f05e69e15]
- **Korrektur** · Farben-Reset erfasst individuelle Statustexte. Gemeinsame Namensfarben und die anfängliche Deckkraft des Bedrohungstexts stimmen. · [d141ed9e8] · [7cab83f0b]
- **Korrektur** · Beim Wechsel des Gruppennamensformats bleiben sichtbare Längengrenzen erhalten. Eigene und gemeinsame Namensgrößen werden richtig vererbt. · [ad3415508] · [777333bba]
- **Geändert** · Die Suche nutzt zum Leeren dasselbe Kreuz wie der Fenstertitel. Beim Überfahren werden aktive Bedienelemente markiert, verdeckte Schalter verlieren den alten Zustand. · [8b61cb4d1] · [51daab0c1]
- **Korrektur** · Die Größenänderung setzt an der gespeicherten Ressourcenbreite an. Angeheftete Verschiebungen und Begrenzungen bleiben beim Loslassen synchron. · [3b80b79b0] · [d53869aed]
- **Korrektur** · Auf Retail 12.2 werden eingeschränkte Raidmarker, Ressourcenwerte und Transparenz berücksichtigt. Bei Zielwechseln kehren Frame- und Castbar-Proben zum richtigen Zustand zurück. · [0d7cd9529] · [a2dd92ec2] · [e5c3bd0da]
- **Korrektur** · Bei Wiederverwendung eines Frames werden Name, Status, Leben und Deckkraft der neuen Einheit zugeordnet. · [bfb023112] · [2730b078b]
- **Korrektur** · Nicht lesbare Bereiche blockieren weder die Ankerauswahl noch die Liste überlappender Elemente. · [4d91af5a8] · [8165373bb]
- **Korrektur** · Änderungen an der Gruppe gehen während einer Vorschauaktualisierung nicht verloren. Power-Verlustspuren bleiben auf sichtbare Gruppenproben begrenzt. · [454716799] · [d28c7bf4a]
- **Korrektur** · Im Kampf gesperrte Änderungen der Sichtbarkeit werden danach nachgeholt, auch beim Ausblenden der Klassenressource. · [7df0a4ed6] · [157cc593c]
- **Korrektur** · Die Standardfarben im Menü und in der Ressourcenanzeige stimmen überein. Gesperrte Farbfelder reagieren nicht, Zeit- und Textproben werden aktualisiert. · [385d75c47] · [ec7191977]
- **Korrektur** · Gemeinsame Gruppen-Look-Anpassungen sind gesperrt, wenn die dafür benötigten Einzelframes nicht verfügbar sind. · [85117e731]
- **Korrektur** · Reine Ansichtswechsel legen keine unnötigen Undo-Schritte an. · [efe909ca8]

<a id="bereich-24"></a>
## 24. Weniger Arbeit bei häufigen Aktualisierungen

### Bis Beta 9

- **Geändert** · Verlauf und Sicherungen können unveränderte Daten gemeinsam nutzen. Die bestehenden Grenzen für die Wiederherstellung bleiben erhalten. · [83703b348] · [60516d11f] · [d88aa9845] · [7156d0a73]
- **Geändert** · Suchtexte und übersetzte Zaubernamen werden bei Bedarf aufbereitet. Eine abgebrochene Suche gibt ihre Zwischendaten wieder frei. · [9dd4db753] · [92bf65f5a] · [2cccee137]
- **Geändert** · Die Look-Auswahl lädt die gewählte Vorlage bei Bedarf. Geschlossene Farbbereiche und Palettenknöpfe werden später aufgebaut. · [f1929be3e] · [4e6f54014] · [4b29d6115]
- **Geändert** · Beim Überfahren einer Vorschau werden gezielt betroffene Griffe aktualisiert. Verborgene Fenster warten bis zum Öffnen, Vorschauen verwenden bereits ermittelte Maße wieder. · [0a0acdfe3] · [130aa2a7f] · [bde8bb573]
- **Geändert** · Lebensbalken, Prozenttexte und Schildprognosen nutzen vorhandene Werte desselben Updates, auch für Dezimalprozente im Raid. · [6891a5136] · [5aa066aa5] · [e6efdf0e7] · [01fc8b3b8]
- **Geändert** · Ausgeschaltete Buff-Erinnerungen, unsichtbare Zusatzbosse und ungenutzte AFK-Timer lösen weniger Arbeit aus. Ein fremder AFK-Wechsel zeichnet nicht die ganze Gruppe neu. · [22c3c6add] · [de78225e5] · [19029b3af] · [88facf4e0]
- **Geändert** · Kanäle vermeiden doppelte Aktualisierungen. Unveränderte verknüpfte Profile bleiben komprimiert. Nach Ladebildschirmen wird nicht jeder Raidframe erneut aufgebaut. · [db207e33c] · [047ab1ed8] · [bc620535c]

### Nach Beta 9

- **Geändert** · Ohne eigene Zauberfilter oder Seelensplitter-Vorhersage entfallen die betreffenden Ereignisse. Mana-Sichtbarkeit ignoriert fremde Ressourcenticks und unveränderte Eiszapfenzahlen werden nicht erneut gesetzt. · [f07f95f75] · [a490981f6] · [2bf9e91ef] · [14efa6672]

## Quellen und Abgrenzung

Der 8.0-Zweig enthält 1.584 eigene Commits gegenüber 7.10, darunter 298 nach Beta 9. 72 Commits liegen nur auf der 7.10-Seite. Deshalb wurde der [direkte Dateivergleich](https://github.com/Mapkov2/MidnightSimpleUnitFrames/compare/a9e411468d19cd1f7393fee1cdddb26792e40511..0fb2928228d9fbbfd6af444db922acc9f4c31586) mit der Entwicklungsgeschichte und den [8.0-Versionshinweisen](https://github.com/Mapkov2/MidnightSimpleUnitFrames/blob/0fb2928228d9fbbfd6af444db922acc9f4c31586/CHANGELOG.md) abgeglichen. Der gemeinsame Vorfahr ist [d78812612](https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/d788126127c4fa19aa699aae886f5b9448c1af5d).

Die beiden Menüindizes enthalten zusammen 9.476 Zeilen in 7.10 und 10.314 im Zielstand. Mehrfach vorkommende Einträge, geänderte Bezeichnungen und neue Suchwege sind darin enthalten. Die Differenz ist keine Anzahl neuer Optionen. Dynamische Menüs und Änderungen im Kampf lassen sich aus diesen Listen allein nicht ableiten.

[46df712c1]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/46df712c1ead9ef9dacfcaffda0cec074e605058
[63f1ddb15]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/63f1ddb15cb189e816d3cdefb38240bab13a5d6f
[67d5f1066]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/67d5f10660770c9a201d6516f7b149ca5919d2f8
[1781385cb]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/1781385cbca268c96f5229ba656f356bad736943
[d95477e4c]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/d95477e4c4ca9d3c603b40170bcf9808158325cb
[98ab8c2e1]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/98ab8c2e13951339ea9deec4f66b4ab12103aec6
[bc1fb7f6f]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/bc1fb7f6f213401b999364e47f69faa9de0d64fb
[74bc5a4d6]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/74bc5a4d6c607c6c9cb6f0b9a0ad91b655aaebdc
[1513887a6]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/1513887a6639f6ff0938c98773c29e22659ace0a
[44633885b]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/44633885bf6b7a848c9c53372a67e5e0c0701b28
[dad0a4980]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/dad0a4980a39b13d7b828437846ef7e46e38c26f
[40c584155]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/40c584155acc2f74a21175e08c1bd43c71a2a8f3
[59434de0f]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/59434de0f65a32c050a133721a6bd70e68d1319d
[d1b79d294]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/d1b79d294a9d01695f7fd03708a90d3ce017af41
[e56214fbc]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/e56214fbc4b4419a27f5fab07689313e73008f86
[4a2798700]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/4a2798700bb9e084289ba09f237e1462f2e76aea
[c468524ee]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/c468524eec1364308a559c429ea3d0dd066e65d5
[db55c5415]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/db55c5415cc2ac90b029976c2e924e5b3ad04cc2
[50e4e3e7b]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/50e4e3e7b31f36d2887b5237332fb3f9f44b09bb
[241ff03ce]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/241ff03ceeb4f245a054e01fa9bbe7d1ad1e5499
[b5e46e5c9]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/b5e46e5c90b1e3576b069e9cb596a59ac83068b5
[731b65396]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/731b65396429f651abea63ff813f7d78007fc547
[808083d0f]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/808083d0f2a762b340ac60bc673416c200dfa2b2
[23a6ea083]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/23a6ea0836c68806391287375a179fc4782b6a0d
[0430de0f0]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/0430de0f020db360aeb2663df31c22ba34ce30fe
[2bf5ff747]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/2bf5ff747d9897bba5371977b8c80e59b60e4b4b
[443bf1e31]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/443bf1e31e02de84e4b0fb3444eae49224380594
[d89a1e3a2]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/d89a1e3a26c61b28481f0879575b9d7b014c42b1
[eac09f377]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/eac09f377b6163c7cf4da7e645da2a9187ea8fa4
[b41cb71ca]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/b41cb71ca4d8ed4bc1c58c541807b8052a0464bf
[9e74de66c]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/9e74de66c8f0a3aab7f0082c28279c6fb888486a
[4001e7940]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/4001e794058cfeb2a564ee0d7a7fd8073296c16d
[e6545d799]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/e6545d799a31daaabc2a0fddbdff17123ed9588b
[eae69d82b]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/eae69d82b4dc6422fce585b3f25dbb613fa4cc08
[550d084c5]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/550d084c586b2392c8db20e01fc3741f240847c6
[2586041b1]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/2586041b1741f416d9bcc9ddb10b6735d2e9d385
[a9974063e]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/a9974063e790b69f83bee7dd1528837e8c3bce4d
[a0afa4c9f]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/a0afa4c9f6a7bae3bee914f7ff263516bce479ed
[aa3b1a882]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/aa3b1a88256b835085f94fb3e69f38f32472e42e
[d9851c511]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/d9851c51176742fd137dc4f7fc1108b09f53f05d
[5520a7e9d]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/5520a7e9d6dafa72944baafab5704069754b737a
[76bcd278d]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/76bcd278da50fbab31d05afe9570e12112f5605d
[bc3433594]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/bc3433594326891ca129732e1620bd54f7169580
[d46322e98]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/d46322e98794620d6a77523285e1446019e2a44b
[51025593e]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/51025593e296825a13a68341bfc2b356d2f61f29
[c83c329c8]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/c83c329c810ce27f93966966271a491df6c5abb0
[dce785802]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/dce785802ac344c97c0c27485a4dc4c2c2a92a04
[d260f39a2]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/d260f39a2a64d88245580f787bccc2d80d1776f1
[a948e248b]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/a948e248bf397b3c4c557eb478294e191f973195
[457708b48]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/457708b48e5908c065cb77ea5eddb96d1c1bbfca
[975d28cfc]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/975d28cfcd8fc9760f5022d1502604afd5cd34c8
[6c2f2e28b]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/6c2f2e28b66e24e350dedbb11a66011df23ee1d9
[a2834dcc4]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/a2834dcc4672ee8a99f8695403f904413126a076
[967b7a581]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/967b7a581cd87f0e0ba2d9737fcc93f5a78c16a7
[a57ece9e2]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/a57ece9e2ff9339ac5d50e590e0d3b06836af000
[12a157eea]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/12a157eeae6d2f5440d0d7f98dab665976b3d16f
[ee59937d1]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/ee59937d12d9a777edff8cbdf56c62a87f559d88
[b2daa9436]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/b2daa9436e35db3257d36e3cb2dfbb49696e68bc
[35de095f5]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/35de095f5a73cd6a8744a6dd2a4c1397c2ab1552
[ddc2252b9]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/ddc2252b91ff98d6ae1dfd4e929db86ac0d2e525
[3e427c02b]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/3e427c02bb335ee8d7b1ea1759bdc28976a57e71
[f07712642]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/f0771264223aa594ac4bb57a2c42b663542bdee3
[67a6ecfe6]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/67a6ecfe6fca09dccd1a863f09fb7d479588aa7f
[974ce321e]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/974ce321eadaa980710cbf141444b866a7da08e9
[83703b348]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/83703b34813e73d8dc9c20112292ea8be655bfca
[9dd4db753]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/9dd4db7531432c9dfe6fddaa1b866effe726bd90
[ab67bc888]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/ab67bc88894d01515be7b736e148a249a4e612d7
[08fcff413]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/08fcff413365c850dc0a932ad85e26d561277480
[cc0831cb3]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/cc0831cb3772e8f8e08d5e6be15c002eb90a13c1
[89a8cc59a]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/89a8cc59afc644cc9d79422d2b36ea107cd12001
[8c863e5c2]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/8c863e5c29c0e38d724dec574fe431d0a83644f3
[61000c7a0]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/61000c7a0c51632e0e1ab65fcf8ea56735aa6338
[343df2fe6]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/343df2fe6f3feb1d3ab7cfcd20c9e6e6be9982f4
[7621b4026]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/7621b402664133ab36eefcbdc46ac3fbe14f7e28
[e82564306]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/e82564306534dc36438ad5d288a04d8f3486e34c
[d135fbbd1]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/d135fbbd1e7df5bf8e834d7583d39a81b06ac421
[cc7d489f4]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/cc7d489f48a9f72283774e65864704daf47f8c59
[f58374b19]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/f58374b19f9f9b325cf421bdbeaf99215247b2fa
[59cf9cf1f]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/59cf9cf1f9474cc503ec824e8077ca6756ff203a
[80cf538a0]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/80cf538a08170cbcbf6733f6ac4feeb3e4f36de7
[70eb58c42]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/70eb58c42ea447497d84020c9d9a56940e4e0fc0
[16200186d]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/16200186de8cad226132e5cf66e4d4f51bdb6973
[4d793717e]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/4d793717e8c52fffa64566778b4ce68751c4924d
[b211747a5]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/b211747a5022a3e8ac3a4fbbbd840e75f7f2196d
[9b9e898dd]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/9b9e898dd2a954f34649a35b04d1ea08815605e3
[f013a0134]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/f013a013489591d4393a57bb38aac49d5e0a5240
[a0ef48eca]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/a0ef48ecafea19325f0bd6230e815e075534f5aa
[349ee1065]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/349ee1065db467e113c39562b76ac2aae3070229
[0e349f048]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/0e349f048652515d4c7b8f674295222e51e2abd6
[9b832ed78]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/9b832ed788321cec6985c9683d4da3b42964319b
[fce2f8a56]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/fce2f8a56b3679a25bc81660b202590146c09af1
[25d193689]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/25d1936893ada3a24f9476aec34a170b599c48ca
[af9e4a215]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/af9e4a215c11819924e29ca7f8f54784e685e9a8
[97f6a9cec]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/97f6a9cec7916724026e09968264e2c80f2332b0
[eaaf8ee7c]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/eaaf8ee7cb9b85a7921c91d6c33f3dc76a0df6c4
[ff4d0083d]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/ff4d0083d7153f8f44b8730770953007ec0c86d0
[2b74d85b2]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/2b74d85b250be6435fdd4cdbe9921ca59043a648
[c1ebd26d2]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/c1ebd26d2eee8142bdeb78d56527e468525a68f6
[92bf65f5a]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/92bf65f5a5e894d173e49e1c5ba88d90885b6e5b
[d5486f4dd]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/d5486f4dd06a195be09dcce0ce1e65a947b19929
[b744dfbef]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/b744dfbefd7d1b569f2216955bb5244747ac11ed
[080a6b8f2]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/080a6b8f2371358bea70dfcd1499d561a73edeeb
[7b8d0d55f]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/7b8d0d55f02058a7a58e8ca7513bf37e9131b7d4
[410e0d05b]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/410e0d05bb68582491ba6424e88240f86cc017a2
[a0426a070]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/a0426a07011fe96b060c5072fecbc31de5344ba0
[aac424a71]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/aac424a7166c94105535af038097ed965c40671f
[2eadc4b9b]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/2eadc4b9bc0bde94010afd27dab6a0b71addb5ab
[d0112b170]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/d0112b170a0c401f5b65503cb77ab415961a6c2f
[de9049a82]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/de9049a82dfd1dbfa58dc8d515e85ea50433a26a
[8238ac67f]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/8238ac67f3a7bea57fffc95394e072171aa4597b
[1d2f178c2]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/1d2f178c27bd35ce77896283d3ddfbe687ac2c39
[460db72b5]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/460db72b5ab66d8e93526f05d9e53bf8cb9e7831
[1a5962e16]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/1a5962e16ce0a1e99407cc1ce7b18746b7eeddbb
[39f1a4168]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/39f1a4168f4fa466a23ea7fd9d7800976bf1d241
[8e1ad7af1]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/8e1ad7af1579d5ab9a7c083709685bd5e4287dd7
[887d7bde1]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/887d7bde13d7ff8ad0fb44e57a967f2ce406a50f
[f852db4ad]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/f852db4ada5bd79538993d193e453ddc5fe57407
[ffdf97469]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/ffdf97469126e2656d365108be8bd11e5e39116b
[f6b583b3b]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/f6b583b3bf94247ca815d5be9ace551265bb26a4
[023afa0a0]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/023afa0a0862798f8c9b8d3b7f8087dd5071596e
[a0869988a]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/a0869988a2495a828be5bf03eea3ad864c8686fd
[34300a860]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/34300a860978f644c2f8dc9b5e644da260538ad9
[b3f3e21c3]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/b3f3e21c39620b6eb194e39e83f7c75db353053e
[20dd7ed14]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/20dd7ed143c13c051825d225398c5aef9abce399
[aa15a5039]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/aa15a50398431abf3a31e52f95c3881b87f1f355
[089ce321e]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/089ce321e32b505d12d48984198a56009a66cda9
[12e2ce4b1]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/12e2ce4b175213bfef55174a9bfbeb82ce67e96f
[8c43f8108]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/8c43f810865bb1066d5a2659fcd33362a3caff78
[ef2d475d7]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/ef2d475d7da50115466b196543d87b064791bf07
[9e31300c6]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/9e31300c617b5365610ccd6192748924fd16146b
[c5e67bf02]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/c5e67bf02d2652bc3e24bca009ea4bde80b20b64
[240552557]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/240552557089dce91722917022d6bd03e18fce5f
[bbbbeee04]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/bbbbeee04bcd4dec1eaae0ed5d28e1c0368e4a53
[677c67e37]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/677c67e37551f7defbe61aeea4dbdff9a084553d
[802762e3f]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/802762e3f50eacc1245ccbc1da09fb39eecdb0ee
[be90f8740]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/be90f8740e4ba7ce53628d08b1a778670a8349c3
[92af76626]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/92af76626d9b37d597160ea2b7a3aaf3a455aa65
[b52c88ce3]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/b52c88ce3e46f7dd86be6e5027fc6dc8284ca742
[d0311b6a4]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/d0311b6a42fd3bb5e33b74814fb0e467056b0736
[1aea1d859]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/1aea1d85929b3137b09f45769fe00ee5cdb4e12c
[4e649cbd5]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/4e649cbd5feaacdeb476e6c91e2aac2e0fe4b066
[7d335f632]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/7d335f63216bd6dff4399c3201ff765ced4b3bef
[e68514aab]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/e68514aab9701319b88739310acf9202584c5f68
[2d5509e84]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/2d5509e84a5f4a17cf9a35b15a6ece9e459d65e7
[34af8ea9c]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/34af8ea9c4b019b4a82f55234ae1b28fc38c5cdc
[50747a27e]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/50747a27e91314549415de1631435bb61e4ad55d
[bc3cfce31]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/bc3cfce3102c0e8f3f99e8d413b3502f532821c7
[aadb938f1]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/aadb938f1a320a95ec35230b0496bb4680715ae1
[af6bca1c9]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/af6bca1c9078212abd43ca786e7a8ed48ac8565a
[bd7f0cf69]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/bd7f0cf695ecb040c4a88f88dfe3489ddb842831
[9eb09fc47]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/9eb09fc471dbc9b1ad9100963f5135a5ed17ffd5
[a30fdab7f]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/a30fdab7fd6f5a5a8844559f9731a19210b9b203
[f81a2a375]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/f81a2a375f32f27e9c418f25a7a35183ef55c32b
[be465ca82]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/be465ca82a05ea6dad5f1f71325fe1b2e92b72b9
[75d970867]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/75d970867da6d2e4e43903f250b431104f291261
[d8fd6d508]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/d8fd6d5083ef98b15124353a0a96b74f24bd94b0
[f2fc9a85c]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/f2fc9a85cef0b1a9952da18ca6b7b93aff7d5c2d
[440ad1536]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/440ad1536b5bad8f293b16e5ac2d8d1ba09095d7
[37d5e4f1b]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/37d5e4f1bd2f7567dd4aae9a2458a3e4fe77a3da
[e22bf55e3]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/e22bf55e36293ef687d3cff232461ddee766c04b
[d8bb72859]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/d8bb7285983dc5e9803396427c84e4f4f6f694c9
[c0e5536f9]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/c0e5536f95ec22330526f7b826cc52601db71eb5
[e20304f5e]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/e20304f5e9f6febd55cb581feb61b21637c844bf
[1f7498b23]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/1f7498b233ee30b7ac1e7e9f15e6cfd89b0d785c
[7243bc864]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/7243bc864f23fb363fbb9d276a4d43a917e4c2b8
[fdd0fef59]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/fdd0fef5983ed6edfc481cc3abc6f6ccb894db5c
[0cc25b1b0]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/0cc25b1b055c4aec19383ce92399904399a381a0
[c029a3aa2]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/c029a3aa230ffe7d4a28c699ca66b1ccf771196a
[f1929be3e]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/f1929be3ef58b290409cc156d0a4ebbb2a0361e3
[0a0acdfe3]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/0a0acdfe30e566e0089ecb4bee41ac94b82bb381
[cad518418]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/cad518418d8fd174963659293d889a92207d3b46
[130aa2a7f]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/130aa2a7fe1d7e45214ff913b5be876fdbfd54f5
[5cf383d5b]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/5cf383d5b311c32eed3020849f57ebf79d7e461d
[229549748]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/229549748a3f7617049775a5eda1a5cddea91786
[507ee11ac]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/507ee11acbcabb2ecf653c8d21cfb5df7126c73c
[edac16b48]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/edac16b48766829405d975e134656defed7ce81d
[be7cbebbb]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/be7cbebbb16e4df5ba1e9d0f6147a037b277308f
[2c1a10150]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/2c1a101500c473315ce1b270ddcbbf3423dfe9f0
[f1e18e770]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/f1e18e770b39581db0e17bf15c58f8e133b90dc5
[711043b87]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/711043b878700ac2473b217088d565052a665093
[d93d063b4]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/d93d063b40a494facef04dbf13a60f652a13f7e8
[6b151b345]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/6b151b345349379a1dd9820629cfef586c4d2d9c
[24d40e4e1]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/24d40e4e16e7f1439a79dd3815857f789a8c1263
[3fab333e3]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/3fab333e37addc31b936453994014a02a45a648f
[6c6837a48]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/6c6837a48fc61eab4afd791e758819e11cbfb49f
[4d4d50031]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/4d4d500318bb6471d9db55083508935e80da2a58
[1802adec0]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/1802adec08cd73ef739d804b22ff827cbaea5d98
[6891a5136]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/6891a5136dce0d3526b1877d9672c8b1b76d75af
[ed2295095]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/ed22950954ccd642213aadd378a8e7dd782aa2e6
[f7a6981cc]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/f7a6981cc52812c6ecb976b94c4b89bdb0cf2fba
[86d761e3c]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/86d761e3c57fd63c2230120ad5289ba9c5fba7a0
[40d45332b]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/40d45332b611b4d2d66941f2615e5184e75a0243
[7da65d888]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/7da65d888ebee559aa1206afec68c605ffebdaa5
[d7242850d]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/d7242850ddc27a98207c0447a2dda23965e9ea34
[5bbd8ff57]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/5bbd8ff57b3fad275e670d82b2bd88aad2a15ce6
[753dd24dd]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/753dd24dde2cf0951aa4e225de617ea0fd2ce9ee
[578da8bfc]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/578da8bfccbda40ba1aaf67d86c9586469954b5e
[6391cfbcc]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/6391cfbccea03c22b022d219f608385ad650e7f0
[e0c1cd3ec]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/e0c1cd3ec452c9c145701beff7de714edaeb23f7
[83f9c88e5]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/83f9c88e5ef6572d238e30bce0afb078e2daef71
[331e1e5e4]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/331e1e5e44043bd4f638b8cd57956945a5259d8d
[3d10ea4b3]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/3d10ea4b37de5521d6b801aa590124df559938a6
[b01f4b410]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/b01f4b410c5e341ed455efdcb8e8f0fe7e725553
[b2802636c]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/b2802636c1c6e5276c1d63dddc728c31b3286df7
[bf2166737]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/bf216673705e7ff5ba56041da7522c2f3945c1fb
[15a271711]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/15a271711e334e2f69f22fa76177f62108bf3486
[2c7ccdca5]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/2c7ccdca5c3365be3774bfec09dcbd1493201e02
[93e805a31]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/93e805a31bd7a16b5e3db4d3b0922c806e0db3ea
[e200fc503]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/e200fc50343ea740e868b868c0cf120ef2385614
[077b94bcc]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/077b94bcc8ff3c2a0c8df9bbcd80cd816373d95d
[4fe9b4c1e]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/4fe9b4c1e710364ee702645887a21a2d9373557e
[2800379fa]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/2800379fa004e1511ed69513c46f4f2af939b15f
[dc9db8223]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/dc9db822335f18b23178c2b8f416d5c6d514c8bc
[3fe2756b7]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/3fe2756b7bad2f000f494f6db516b7496d230f7e
[8ec45c908]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/8ec45c908e240f6b2fff4bbcae77f356176f0e0f
[1601c6bfa]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/1601c6bfa6cc89fe7a35869fee974283f5b31a7d
[173818cbe]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/173818cbe51080580fc2e0063988f325441d4b60
[fd8a2013c]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/fd8a2013c691a5c9799cd80147546d163a3dfc2c
[fb34bf793]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/fb34bf79301126b90b3ef9c7ca741ddc5c1728ed
[3f3c36c9a]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/3f3c36c9adb4c82472e0137d710c3bb928ad1cad
[9b7e9069a]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/9b7e9069a5849ec217efb58b35608c3e52870f97
[686c63459]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/686c6345984072548f8136c7dcdfe801ed36be93
[28ee60360]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/28ee6036071be26201611504138a3f1a2a486615
[19ae20799]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/19ae2079997381347b7023c223360510e8df12d3
[373e3ec33]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/373e3ec33c8933b986b64ab2ad70977a5d751293
[ccfdbcb8d]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/ccfdbcb8db2a72b4b3c67795b2619637102f1f32
[feb9703fc]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/feb9703fcc503b8b7f44411b90757b3946b48aea
[45b1f4d36]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/45b1f4d36ef28e915308db36eba4dc5b25e8276c
[ff0b2b08a]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/ff0b2b08aca074b100f41683a976d06aa43c1cf1
[937784bf2]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/937784bf2defa4d57b2217e657f0245936401d38
[1df7a2ed8]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/1df7a2ed8bb1a5672145afc640653898b9d39bd1
[a56d33b7f]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/a56d33b7fea6699b1403e62828e658d2700fd1fe
[59d8bbe04]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/59d8bbe0452f5001c60701a663a19d0ec0fff454
[e9607e71c]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/e9607e71c8a838e37ea0fab6b07c9a95f9b6fb28
[5d796c99b]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/5d796c99bc383ea7fa397cac7ff70ad914d5b678
[e19eb8c8c]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/e19eb8c8ce8a3a03460d87e1b530a49a8340147e
[a26e404b1]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/a26e404b1abc65b13c424e6b2662493cffa0c24e
[9c1541cd7]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/9c1541cd77602a6aa7157372548702a7b21f498d
[a880f91f8]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/a880f91f842a2cded393e9cc6a917313214c7a0f
[fec90b185]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/fec90b18555e45667e036554eeceb31a543d39ca
[ff6621bae]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/ff6621bae17f3d473b3fb921314877dffa51d1a3
[425e2cfe6]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/425e2cfe6d2cbc64116d9bc13371ccab2d213163
[088df395f]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/088df395f8ab663205414265a6d55ecd7f41eb0e
[4e36a45c1]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/4e36a45c16ef2fd92925ef3d4c21e46c854e4247
[607d37f1d]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/607d37f1dee50f83909656aa8e0419badfa0d00c
[f9dc6ac62]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/f9dc6ac629636348601d77e19a08bbc47f4b1b34
[5ffcd9612]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/5ffcd9612def1f16a9c311c0ce1022671e998b73
[f8563b528]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/f8563b5289ee9b5880b1e2fa489cac0a86f0fa7f
[5d28da63d]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/5d28da63d0e9933f0ac9ebfec74b653e5b82517b
[db84eb7a7]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/db84eb7a7e855d80ca4a51f6bcd79ca50e184fb5
[7e0355af2]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/7e0355af27e373e106125d810fdea70c70e7841f
[b02eee276]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/b02eee276d4694a8a1ea0061bf339dd7ccb25818
[f536d6374]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/f536d6374673d0c905cc2242015dc20099dabd0a
[e4605be47]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/e4605be476f2c94ccffa00c556ad9cffa8ed8ab9
[b686ba5f0]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/b686ba5f055d3d32b71d4a779b1e6473f551a695
[bf5d8f8f9]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/bf5d8f8f9b071dccf8982a12a5142d8d1aed9e59
[22ff16957]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/22ff16957550ee3bfe5a49b61960b1c9ca3c53cc
[af23a3b37]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/af23a3b377c15b020ce39cb3d7d8ea566627bebf
[2f3ad6c3a]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/2f3ad6c3a34b3294ee8503bbf19b2575a1227547
[92712323a]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/92712323a51de17318b7d95812078949ae047c54
[9314b7265]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/9314b7265d45f413feb88c1cf1c3a952daf4eb8d
[f05c3819c]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/f05c3819cedd2123a83096bd0581a93071369a98
[5ae0a280b]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/5ae0a280b5fed82149f715dcab99c2872a0f1606
[e6cf9b73c]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/e6cf9b73cf3413fc19710909b53ca53e1ef52b8f
[338138449]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/3381384496582dbaae4dcdb73065d47aff37c26b
[cd37d24e3]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/cd37d24e39701323ccfd75434f12ddaa6ee26525
[f72c0aa17]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/f72c0aa17fddc39766cbfeb5c0cf3d0dba132a5f
[a97356ea4]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/a97356ea4147a56595d8c30fd2d8942c4a01334e
[793df7179]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/793df7179843d009f914eb7bf6d80c34a1a017f0
[8f6d16604]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/8f6d166041528cbeccdc5687ca9e11082e651fcc
[4578d5fd7]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/4578d5fd791cfc9d3a50a9191bf24120e185ab06
[fd49cad10]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/fd49cad106ef44f4c0fe2f844c9dd0009e07c163
[ef028d513]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/ef028d5135416a8d2cce1d5de979319e23ebaf55
[7e021498f]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/7e021498f0e18834e9859cf5f9da235b41c0eca1
[801aa1e7f]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/801aa1e7f05c05867d185c43907539c6fd718e94
[36013dd65]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/36013dd6536e8fc304a266cff8590024835666c7
[aad8cd479]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/aad8cd4796ff69a5ea11740da085b8678d3a60c9
[edfc4988e]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/edfc4988e0c44a07ff5868433e4526d80ddd2963
[b92446229]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/b92446229ed8d615033d6127b62d1cd48826e5ed
[6881b3fe7]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/6881b3fe7253901983c09f48712b11bbd07d3708
[3cdebb020]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/3cdebb020589f63421154848d73b08fe3e9cf3b7
[52616c56f]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/52616c56f65a75b71f9e965aa3e2b2e6534c5719
[293f8473e]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/293f8473e60a1fcec42ff4d184651d2ccafef7f0
[1d7631b7c]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/1d7631b7c71ed70c5994758b864b53848d44fd1c
[9e711e51e]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/9e711e51e32a887d46d4069631d6f8c207f964fa
[5aeb85c95]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/5aeb85c95e703228acd3b4ece9fdfa1c80194383
[37d221604]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/37d221604b34b7270b8f0e18f0c49dd6a42ae1c9
[9ad8f6ea0]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/9ad8f6ea0202cfcf1a176e472482af4a9bc210e2
[5262cfc12]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/5262cfc12a30b6e9bb1ecc266344293303b5f318
[0defad36e]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/0defad36e142cd6414d1d0f74d12f8ea99dbc07f
[8e7b1a958]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/8e7b1a9586765317d0b169e49f4e8cb581764a12
[a7416a2ff]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/a7416a2ff3e0b698b2b1e5aec98cb1989423a8ca
[b1b432339]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/b1b43233932b0cabd75603452e35f0c563633cb3
[996bac4e2]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/996bac4e2636afde6d10ebb723174f1c7a02f720
[e2137ecb1]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/e2137ecb1b2611d0344e830182e71e303c1fce68
[1edc793d1]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/1edc793d119bbb893b5cc74e73d4f1c96249adde
[f67d5bfff]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/f67d5bfff7fbd7ce4aa87602900804f516d530db
[a64d5764c]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/a64d5764c324fd234cac8cac6bc2eece0c7a50e3
[d7ed871ea]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/d7ed871ea646f28f5a60cd8778993f3eaa18ce74
[658b6c118]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/658b6c118e7fc6749401b48bd23ef976aa1d1ce4
[e54408f26]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/e54408f262b698d7c58aa902c0669df188f5140a
[1f81f15e4]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/1f81f15e4a6fc3d4d881df053893adc00ead6506
[6a1960fb6]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/6a1960fb6220d4dddc1588ed3dcb9983e20c3f7a
[b6301c2fe]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/b6301c2fe6b8f964978e259eba53cff735fb85e7
[0fce93a25]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/0fce93a259c46b011f0bb906192548c94855e197
[ebd25db79]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/ebd25db797ce8d6860a947b972eb93c371626c5b
[10ef41df9]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/10ef41df9a60ffd8de06381859b4074b120a9172
[2d5561baf]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/2d5561baf73901b9a3da022e0aa139d97572fb5f
[c4b7d9945]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/c4b7d9945b69799d3d970f8c95eeb385319af2fe
[8d5e5c624]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/8d5e5c6242e3040e3e8f2473690e109d48684d0d
[7abf86506]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/7abf865064bf5ed15ec3a306e5d654ee4dc2536e
[ded6721aa]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/ded6721aaf95a276c96d38df52da670db3c86312
[c8e6be653]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/c8e6be653cc46b01b2a92c99108cde2bcf63fa46
[72d4873ea]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/72d4873ea7e04b087f3fb69167e06be4334a50cb
[69264eb71]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/69264eb71befca6d4f03697c0aac6c5419db6bf5
[6efb35fcd]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/6efb35fcdbbbf7a7b1fa98523f76528e894197a7
[fac8ecc23]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/fac8ecc2343fa81845afe9b4c9734929b2487e96
[fe774d9f5]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/fe774d9f520c0eaffcf9c5c321982026aa905d2e
[3ae6510fd]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/3ae6510fddceea7606e139147d98d333a451efd2
[858ca766b]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/858ca766bd1df6d476121faf9ab4c16be9256419
[58f1c338f]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/58f1c338f7bcc6db998c14ebf9d9ded6e8110bc6
[ed0e4df81]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/ed0e4df81f85df424d7263fe1bbf0519a01fe00d
[21a3e9b56]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/21a3e9b5648c435b72fe449c839a17ad8efe0e3c
[7f44b2fa0]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/7f44b2fa01e8bdeea78b270c42934fe525af56ff
[64271e37e]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/64271e37e8d5d84077672ecd64cc1e85d7e627f7
[f6dadd389]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/f6dadd389282d83e7c1a3bafd54de3da814e9510
[3673f0106]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/3673f01068659e12b2b3f023171ea6916805fd40
[984d31108]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/984d311088897b54d31effdbd081f6b6ff5ab2ed
[a2355b1f4]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/a2355b1f46eb8349c6a9480ab209fd8cef07a96f
[07b3fc261]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/07b3fc261743ed2020344042b8fbc8803b78712f
[8385a8506]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/8385a8506e71fcb44c8ef7b151cd02df09cbb892
[9c66af10c]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/9c66af10c6064dfef0f1265918869ebe41ed1747
[a648a2116]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/a648a21169224296eb9064e9eeb0b880964c4d47
[a68016d6a]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/a68016d6acf1d066496740b4916942b1b80652e9
[cefec7fee]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/cefec7fee422740c674cde862132d6afa7edae8a
[53095c849]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/53095c849dba5617f649fecd4efc09f9c04cd8c6
[28c0ee6c6]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/28c0ee6c6bb4e0e717d5a0c1cc219cfd05cbce83
[2fce53e4f]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/2fce53e4fc3f741d21469402ed463638112f6b49
[f9bf85bd0]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/f9bf85bd0390efb12aa311eb1ceb692362760997
[1fd3b1b56]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/1fd3b1b5659c801eaaed5f147d0455e426273f3f
[df5e03e10]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/df5e03e1040fc163c95021cf740c26d6724c1e40
[49f379125]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/49f3791255bc8ffce4b069b4e15d2c86a1944a1f
[08e51fff2]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/08e51fff25e6c5fc48d1a76d83be789c15bb4ddc
[041b91fcd]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/041b91fcd3ff9c0ad4ef2dd96c13f200d107315c
[359770e8b]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/359770e8bdc0438814a7e84ac92f2cd28fe81213
[0662ae754]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/0662ae7543f4f9f7c214e5f736017621df17fc3c
[e6c741968]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/e6c7419686d2553c87523e98201dc6720f833af8
[df28e6942]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/df28e6942ed609f8967ade99801de448f3d01281
[f007b148f]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/f007b148f3d2ea195b4d6a7bfbcdabc607c5d287
[293a3d4db]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/293a3d4dbc03bf502970eb4706ebdb5d96fb4d8a
[861f9eaaf]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/861f9eaaf6fd071c975ba7c49f832f1442284888
[22c3c6add]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/22c3c6adda220878f85005d678085785d70fa5b9
[c3f7a4ce6]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/c3f7a4ce6ef2907afc14609f5e0a061b7034ac65
[e9c8e3ad3]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/e9c8e3ad3000b87aaa42253829d9aa2e739de3d3
[61a0338ea]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/61a0338ea08a929932cced5bc1c57541d2d25de2
[9e24585a4]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/9e24585a4db2ef04b2c934a9c631d05658677065
[93163397b]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/93163397b97265a1f9090f15aee7729670ab2e8b
[653e3ee36]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/653e3ee36acb7352efa5ad1f0692e4b10638a791
[505580179]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/505580179a606956c7e763dbbe61798791ed2ff7
[ffcfc960d]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/ffcfc960d582183d3efb1c49e70a3211430aa300
[0f536b78c]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/0f536b78cf1b0efef9dec5ad902f33033244540d
[e3588f129]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/e3588f129f2a8b9d3dba7451c1b48c226e3c90e3
[ededb363b]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/ededb363bbaccfbe47d062080c829d494dfcd38c
[b45f2d7a0]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/b45f2d7a0710eb6c1a98eebbeba7ba55485e5830
[a7c346933]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/a7c34693399ea96249453992eccc9f19ca93cb95
[9a6e784a4]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/9a6e784a41f09a336b4f15a8c78ea2e3767642a1
[7f14393b0]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/7f14393b0dd5267b2a5b6bdbd9bd5c8804f2d3de
[a6f3f5abf]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/a6f3f5abf18d674bc56a39a69245af93d83a1ea0
[09a23707b]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/09a23707b7d5e280d30963fc8d04fc4f3217e3ca
[de78225e5]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/de78225e5b6fb0d8c47915ffe9041062e4cda976
[19029b3af]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/19029b3afd6a8ecd4a54b827f2cc5189506fa4a3
[334e81860]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/334e818605b9f5d855c79344a8e55b63739a8b38
[f400095c1]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/f400095c1c9d061f4ae18193cfbbb3220cfee98a
[741daf5aa]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/741daf5aa1185e7d2776ce15134efbdc1d0143b9
[34554d697]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/34554d69773f8b17ea461074416114d7a6d5d757
[0cc19d9df]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/0cc19d9dff5911b777337d0d0a391b585e424f84
[331635b09]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/331635b09c34591022f75d3ef48ea3dc6660750e
[9bc9d1050]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/9bc9d1050bb7ab563bea33749aaaf735bcaed36d
[434fa4c58]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/434fa4c58a45b3cbaf642ee52a893dc6075dcbf0
[0fcd8bffa]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/0fcd8bffafdbafa3f939c3b5d2d0741cf99e997e
[acec95b5a]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/acec95b5a7cd0f287dd3e291769047c9a6e41de4
[f240f4a78]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/f240f4a78d723f9b7d2b5b24c5f87adb7e5d1c45
[28f0c6d56]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/28f0c6d5617a49590386717f76d0b7ff64b531e2
[321381cab]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/321381cab29ae83dd52ca03dbc4391bbb2261fd0
[eec58dcb3]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/eec58dcb3fc8b2fde98891e8f8782377855941a5
[e14de3754]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/e14de37546087b5528880211233429bcd9fbcfee
[cee7e6612]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/cee7e6612c2b1f4c27b3ac397a6e4ca0133a2595
[927a7e616]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/927a7e61608b8c4cd8cacc7c809771787e1cf2d5
[a1b655709]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/a1b655709b8a41634e4e52a435dbe0bdf534147d
[79880303a]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/79880303ad5fad99329cabbd892d9dbad1fab65f
[b79ad3ecd]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/b79ad3ecd41ecb183b1223fd0d18d25890b2e9b3
[ddfe03dc9]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/ddfe03dc9b0b538c8f2296db3550352157dedf03
[43671fdf2]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/43671fdf2fe1cac5fca22b4746a9aa6b5289b41a
[9a20592cc]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/9a20592cce3d0e6f122212c78a9722a9a86ff6cc
[bb620feba]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/bb620feba0f5d2f7aef2aa2e0cb29689ca8c1d4a
[a8493e64d]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/a8493e64dfd98b1a98979344060b13452d7ae759
[3e2ff92c1]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/3e2ff92c1c4f4d26eaf8db9a7227131c1adc73b1
[a4e1dabc1]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/a4e1dabc1b6435a2fe80c881b8bc3f31393d53a0
[1d47b3a7e]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/1d47b3a7ec28fb5e3d041dfe3bca949897107ba2
[82a426580]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/82a426580fc4d83d40423459a1692db406840d9b
[78b9ff658]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/78b9ff6585cb59011500db68ca30d454cf6de1c0
[645927dc3]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/645927dc3dfb91baf18df6afb29c00ae56aa761a
[10cdd74a1]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/10cdd74a1aa40df874de45cda81b5b797b6fa643
[ffce7399d]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/ffce7399d3f5994eef4af904aa51522be8cf7e74
[3055d67d7]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/3055d67d7356e4a6bc30a5bce98d8664ced5f22d
[c6f91b31a]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/c6f91b31ad006bc5d3e61388ff4c12b63df08182
[f5bad632c]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/f5bad632c0a8f870d6da83594d7c9f0d61cf7b61
[934419e6c]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/934419e6c849646316f244840fd2fccbfd361104
[5b26fba40]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/5b26fba40c617777ad08f442bdf34d16e7f0f3bf
[166def3fd]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/166def3fdb5ffd8159f30779c5430e14675f0de6
[07258a19b]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/07258a19bbb4bb982137085f87663466767be5b9
[0b48b5dbf]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/0b48b5dbfd06bc877fbfb87d6f7e721313908dce
[552e174ae]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/552e174aefe61b7933d31f6d4d295a0d2afc52d6
[7964ebc45]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/7964ebc45889d8a2269b5221886347049f122edc
[ea5eb823b]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/ea5eb823b4e5cccf33d11f1e444bb0d631ff6198
[0ce114e64]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/0ce114e641bc3a153342400c6f2de2176cc6b90f
[9505b8242]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/9505b8242d71e2a9b7e0649117adc45a158f2313
[b2251c5c6]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/b2251c5c6c1e8bbdf4e8cbb6b9e7f9cefb426ef9
[a424de2c7]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/a424de2c7f58991fe15172b8d899c1cb5617aa37
[d2e3d3e06]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/d2e3d3e065601118f909e8cefa1ed7db52a409a5
[8922ff224]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/8922ff22433869f5688dfdad0d6c3b23b85b64ff
[f7a6bbe59]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/f7a6bbe5989edf734163f6f97fc93176523a5b3c
[401ed8511]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/401ed8511e8e3f6bd5d7d11a7a553d95d508478e
[6a98be118]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/6a98be118bfbef8167a2d7c0154321aaabf8b4bd
[386be21c5]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/386be21c5ef440a26e723523cc76658d9c9f6723
[ece74b144]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/ece74b14467c7267c0f3ad97e6288e9e72ae7c60
[1b12d6225]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/1b12d622573247265ee54fb176fe8680d56a0479
[86de3a6a0]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/86de3a6a066a848216c82168aaf5cbb9bf22b00b
[1551d2ea6]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/1551d2ea6cf27531596ba56e4f78bcba688c6c21
[56213b10f]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/56213b10f6f9b716d738d2d04df93340f03f4473
[aedbbe3d1]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/aedbbe3d1aaf46f0c399b16ae9a25212c9b5d427
[d00969918]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/d009699189857a1a6af263b42c65b27923707337
[f9a48f63c]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/f9a48f63c5cbd40c4b665cf078d64c81d3375a73
[041852b29]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/041852b299589191a56ee7264476f343cdc3ddee
[deb8bde84]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/deb8bde844d0a2cc80a4322f6ffa8cb95308bc66
[b08401c7c]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/b08401c7c78a0fae18923505dc3a0e10ecd4dcc7
[b5d9a5cc6]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/b5d9a5cc657993455aa1a77d8d05b8e0ae4c1996
[7f4528e80]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/7f4528e8021160b3714e8cccdec39dc83f723ba0
[b05fb2e24]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/b05fb2e24113078a8609256f91f047206e9e386b
[4edd1b14e]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/4edd1b14e55a5093eed7a3868a175ab6d4c3952a
[cbf237f83]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/cbf237f836410bc44a9b17c9b7861f866f753b49
[3ea890c63]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/3ea890c6395848ca695e7c1837da304e17631c4e
[acc269c3c]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/acc269c3c11ed0a6e3b1620fa6d9c21125725e58
[221948a4a]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/221948a4a26dd8dfc9023ba234e7d37b91625359
[eb22d32ba]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/eb22d32ba714542c955845fb650738a4467bd4ef
[a2bfa1003]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/a2bfa100358f997cc23bbc5397dd9d1fb332bd1f
[ea0c72b2f]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/ea0c72b2f3cc85fb9f2035521eb1860f82d7c4cc
[874f7f65a]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/874f7f65a253ded0ce3eb7bff5e3ef3c5a0035f9
[075482b97]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/075482b97a0b9078a6a01544bf8fbf7a117cbd9c
[37aaf159c]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/37aaf159c14ea5926f001bddcd0762312ba632e7
[6f22d2146]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/6f22d21462c56d4bc4b6d39e68f6a52c4c62f65d
[af5b85bf2]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/af5b85bf28b4b55f4654b9bff6d825808c753bce
[b6f5e92bd]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/b6f5e92bdd14a2f3946cf2c980eae8b16aaa55ef
[0f66c7865]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/0f66c786501be56518081159e816feb954ababd8
[084b571bd]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/084b571bd111198f28d6f018a184ce82c93bba13
[830b7e87b]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/830b7e87b0c8710b75467fa97a230cdb96fa3344
[ca795e88e]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/ca795e88e4bf996a764aec41657ff319036ec5ac
[992573a98]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/992573a9862f836c8237b8ffaef82e7845e4ab69
[42db369b4]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/42db369b4f3e3b01805f7254119e6760338848bb
[66afb9eb6]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/66afb9eb6614255d8115a4b1c04378a91ba6eed7
[d0ce7c5f7]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/d0ce7c5f7946b2c46c6a15a9963c34843c4c5dcb
[6a8b5a47e]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/6a8b5a47e0651313b66a1ace8787202f4c4efaaf
[ee8fd9e75]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/ee8fd9e75fb48c355a353491e35126294777252c
[6e0cd64c9]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/6e0cd64c967aadcbafe998ed3bd9ce9a0c7305b0
[110786c83]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/110786c83d7c21cede69c40bfb1a5198b36e627b
[4bdacd3af]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/4bdacd3afad6d533f8c37c02b0ee2f488e8658d6
[b4fb601c0]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/b4fb601c00f0638506bc63065d8c809c5aecfe11
[008bb5b94]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/008bb5b9469191eb879bf576f3453e47dbe016e5
[f7011b82a]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/f7011b82a708face3029b5451a646948b42b3aa3
[fc9164f97]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/fc9164f97684bd64aee997b9c1bee4b9ef713d84
[1d80742b4]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/1d80742b4c450d2827a51c29bcdaf2021cd9854a
[47b6d647e]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/47b6d647e092b5e08fea72c7491ad4800151ab2e
[73762a1c4]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/73762a1c470afcc4d41c8c729e982039bcf5620a
[d4a19e05c]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/d4a19e05c71322041836213bb6feab9c343c4bcb
[bb59aaec3]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/bb59aaec3cce2d8d06915a6357d43d5599e07c8e
[621b4370b]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/621b4370b8beda7e624d4bdaaf57c7c825753736
[290dcb617]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/290dcb6177865a96d208a1c1f30132ce778324b8
[de1235e9d]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/de1235e9df8fa17fd5514676ead134299a24da4e
[e351d155e]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/e351d155eeba0a57bad9ab13011fef7fb3beb5d8
[82b086560]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/82b0865607a71f4b70fec2030684e5086d5cb624
[d99e36557]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/d99e365572ab20100be95d5500d0aa8e283eca6a
[c35ceb883]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/c35ceb883ade53815e4d80daefe837b3bbc3212e
[2d0dcf5a6]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/2d0dcf5a635a563279dd60da919d2637a6cfb2b5
[88facf4e0]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/88facf4e0b10de6eb3aec1072de00249ffa8f034
[ec9bd24c3]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/ec9bd24c378c895c91c9e22c1f599c2769ce11d9
[35092daef]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/35092daef08eb875be9a7f19adf28e5300549367
[9533436ec]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/9533436eca10b6cbab06804ee520bc5fab68e60a
[44f55d0a0]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/44f55d0a03c71f1e6e8b6ebf003f329d26edf7d3
[675ef1351]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/675ef13518a21aa27f858d8c36268bac1509d504
[59aafd443]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/59aafd4432428284fd38e881d20d6e57e3a718b5
[db30e0329]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/db30e032909103ed2aa1a182fb0b1a812220ac15
[70f41ce13]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/70f41ce133bb121441c208df83e410cd3fd42c24
[8010b5b11]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/8010b5b11e6b5d30b85e88a90cfcb367138897e7
[815f8d8b2]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/815f8d8b28f6de200e07e216d643d664f71fda00
[2cb65bb6f]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/2cb65bb6f52647c078da12743aadb03dc4ba50eb
[4bccb9f6d]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/4bccb9f6d3dcc41aa613367fbf99f6139d99940b
[47db99035]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/47db990351aa74ede67ee5979b11950629115996
[79ed01d9c]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/79ed01d9ca3d2a50bc783e3df970bc05060ddd50
[20839e10d]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/20839e10ddcdbab0306d442291ee9275c759930b
[956648293]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/956648293962dfd793c71bcb2af7177936d548a5
[28ac55c18]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/28ac55c18137c0267c7b10ad47ec18420be3e6f6
[35c76999b]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/35c76999bd6ed2a88aaacd74be2b1dacd7e89a3d
[65d45d45b]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/65d45d45b1eba8a38e75d03959ab37ff6813810d
[6dbdf8ab8]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/6dbdf8ab88e07029c5f90fa33367dfc1fb1aa3b3
[a11fa9d9e]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/a11fa9d9e3c8402cc46a44c9c03a1d58edc26d6d
[7ac2ca64d]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/7ac2ca64d6f90edfe573bc5866ae0648d206966b
[4acdd6c9e]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/4acdd6c9e6b633f5b4cae04ed256f7827c2d32d7
[54b865965]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/54b865965cc5d6fae9c80fb68fa431acc40db072
[037bf8aaa]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/037bf8aaa0b9b40ab678d330fa711309ce3e1bb1
[24a6b5cbc]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/24a6b5cbc1f22647491261567e41ee1b98359437
[f360200d1]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/f360200d12578713a9ab47ce862f1c45ced4bec1
[10e73a9bc]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/10e73a9bc4d9eff09b916dfeaba4798b71b95718
[21cab302d]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/21cab302d5839c0d6a0d791b962225349d2f56f1
[a1dfa75a6]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/a1dfa75a632c6b65db3800813278c62f3fe36b3b
[ce5c4cd58]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/ce5c4cd5851784563d3b13abb8aab926b46d850f
[a22f9ae97]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/a22f9ae97733cdd2b58dbcc1e63b48cd14814b4c
[81ab0e7ae]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/81ab0e7ae9463a77bddfcc16a91ae3af66b5f5a4
[c504d640c]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/c504d640c01d0634e45fd6a5663c83b43f539377
[4d3f14752]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/4d3f14752289ae79f6954e36631dc115dfe5b0d1
[d3c6ef25f]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/d3c6ef25fa65b166cfb91832aa6b68f2aca56013
[8a1f637ef]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/8a1f637efb63e8f6aab639a8eaf733f18f00de51
[14d7e9d4f]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/14d7e9d4f6692e099731f0a8b7a2907f16e4e09a
[a485c9678]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/a485c96788e00571b34596ae34deeb9bea23971a
[1217360fa]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/1217360fa1be5c5eba5bc98046c90f8eb484820d
[3aa19e6f5]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/3aa19e6f540402adf4c8b72b80f1b817dd8030bd
[14a695f20]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/14a695f207e664cc145c89ae26668c1da4fd14de
[d877ea4f1]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/d877ea4f194ea6b31ef434527121abb4f4ad6c3b
[43ef72f2d]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/43ef72f2de992105af124185e73837d623d4b869
[2dc771697]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/2dc7716971df2e981c87960985689f4f8e684a06
[7437423f0]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/7437423f012f270a20ded38b764d70a5bfea0c91
[e34b59336]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/e34b5933632b3e0aa139e344a75d456edbb2f7db
[c99746834]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/c9974683433b26a424f6a6b8ae81dc6a7c9729d4
[9515963b8]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/9515963b8ca5f7231e5b74dfb7375e05694d33ae
[ac0e0ce79]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/ac0e0ce79f47af375fba32dc4e5c87737b4e42dd
[943ac7e93]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/943ac7e93a108df3a5112e51942ef60c66b0354c
[a2f3df8bb]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/a2f3df8bb10bcbe4dd3545202c18765d5513dfa5
[deef05298]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/deef05298cf530469adebbd6e867cefa3dd64e4c
[63490371a]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/63490371aa8ccd5e911d7b188176a85062ae3a44
[fa6dacb56]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/fa6dacb562d0e3cebf72b793c851df6f79db90f1
[4dc1cacdd]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/4dc1cacdd59e0c4248047c894ee4d90e67a567c5
[30b65d462]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/30b65d46250568ec40b2dc57d2515f7381882270
[154cb8e46]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/154cb8e463183c25f761dbfc7e3a5bc115d2030f
[3f1a50a9a]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/3f1a50a9abd8fde442f4f92fc6d370058873f718
[5c4f8c4e4]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/5c4f8c4e4fb1ea64b8a83eff99c01f5daf405af3
[8c356e5b9]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/8c356e5b93c2217a9fad0ce0257fcc3679438704
[049dabf29]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/049dabf295f17a5e6f494a29f2a6a6aa2f03505f
[145482394]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/1454823945789b5b47a73304fd9108c75005a7a9
[c85b541f2]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/c85b541f262af6d5e3bacfec18f608a02efd8ce3
[234e81f22]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/234e81f22625772163bcb9b9d841500d8cb39d8d
[e074c2ede]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/e074c2edee158f17fbc8ba19a88fe468d812d809
[cfd9ab8f8]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/cfd9ab8f894020ed33d2e88a687256e6409de934
[e9e5c9062]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/e9e5c90621aafb5f4bfebdac393a4bd81e226323
[e86a50626]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/e86a50626b1fe32985984048038b6e624b079f2e
[8fb0c7c3d]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/8fb0c7c3d56e44b94dc490f0c513240e3428a917
[82368a3e6]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/82368a3e6d26171839d604d807a01ba8cc0c3e07
[b99a9db1c]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/b99a9db1cb18d3b4a5c6c173437f6f00c2f10f92
[d0c9d0fc9]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/d0c9d0fc9867fe9ebf2864a0ebc0f86527fa76f1
[d54296c58]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/d54296c5808bdb33a8f7ffedf6c1a507c29db731
[040301100]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/040301100b96873bbaeb098f1fc68207c87cbc52
[b88e8f55b]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/b88e8f55bc65c3060741362dddc5e3cd9ff5db91
[29e0f8a9b]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/29e0f8a9bbd75a52b043d11766aa687a26e268a5
[7199c6fe5]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/7199c6fe52e4556650c5c55a373329263c6af5f2
[5b4abf747]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/5b4abf747d945b384328913ec7188fd0cfd04505
[bc72f4c09]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/bc72f4c094e498e5d474b3eb6364f999ea92ad89
[8da647409]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/8da64740940eb50391cb8755a7357d71ce4da65d
[b1bfa62c7]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/b1bfa62c706c654f927e89e0bfe980c0e7ed4049
[397c35fc5]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/397c35fc59b2fb565ddb2bd9d197885b18315bc6
[e2e8e7b54]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/e2e8e7b54db2b749d328b33429ca317bd2152754
[799d085fa]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/799d085fab5131345eeb4941dcc6b5f59a76797d
[0cbd9d6b2]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/0cbd9d6b2c909161b82fcbe75a6f2719a8d9cd66
[c12ba17f1]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/c12ba17f103031b9e03a8d5ce515eeb0be88c63f
[7ee910f2b]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/7ee910f2b0e2e2a4cf1fc5796ee4673753df0b70
[f05e69e15]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/f05e69e156358d4311ea30b6d4d769fce8360844
[7cd00e790]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/7cd00e7909c23e7152ad0cc91c75a0fcec2252cc
[5aee78f24]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/5aee78f241bda7acedaca24f6c67b9bbb2ebd99e
[a69a53ffc]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/a69a53ffccd67964e146f4ac9ca8f2da0dd118b0
[d141ed9e8]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/d141ed9e83ca032dc20671c0e7e417214d747113
[5f2abc97a]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/5f2abc97a2c7921ea1659c884cb27b476d3ca2bf
[0a585cb02]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/0a585cb027af585c7b8e274a5da5dadfdb923758
[15cc02eb6]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/15cc02eb677086ab88d5f2c30726145b415f3f5c
[0c3d66efc]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/0c3d66efc6e0b1a65ff7832b067de07db6fb15b8
[408904226]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/408904226f68731eac892c1acbb0b6f6352907e4
[3c7c646f3]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/3c7c646f38c65f26484f27f7da4c1e39a0927354
[176d33e96]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/176d33e960caf155a8aa0210b98c95b02bf0fb4c
[0bb596cea]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/0bb596cea974788b431d88d5fb09ed3b40f9ef78
[8bef29af7]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/8bef29af73975552732262791ce0fbaa15850344
[fc3afda7e]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/fc3afda7ef2bb550ca99d0c16f78448bb7430469
[056df6457]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/056df645726ad1c4615c31c6c591463586ccda57
[91104ed55]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/91104ed55ec62f1f5c3da8dbb3bb2b2f275d629d
[389003129]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/3890031298df158e345023cc6e65aff924365970
[54203b8ad]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/54203b8ad96b6a1fd6ea93cd9be5275e8214ad27
[422164d4f]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/422164d4fcf15bebe4d0cf1ecf6d6b32550b60e4
[4ef16620a]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/4ef16620a67474ab79a7fcea14eab7694823c2e9
[cf52f8ba5]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/cf52f8ba560c13ecf76480c9912a3c8619ead832
[3aaf2c2c2]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/3aaf2c2c2df46a8a5eff14ce8cbd714f9021565d
[33110db99]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/33110db996020d6829933406aea66f0dcdcc6f69
[636616d9d]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/636616d9d090cd570fe939dd12809cd9d3bdd840
[7cab83f0b]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/7cab83f0b753beca24a92cfc4b9dd5eb3d89c8d8
[ad3415508]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/ad3415508e7c6f0c178d0a98a9380a73e44c21c7
[8b61cb4d1]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/8b61cb4d134fb49596d0ca91cd0e8dc20c3439eb
[14520270e]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/14520270e94513dd1c2e7d81746ba7c0b6d67526
[3b80b79b0]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/3b80b79b0a8e09b82ad1000e5b1969acc18f6626
[c3fd9f647]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/c3fd9f64733db837c0f05d67ab16412cd71e3f04
[d414f45c7]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/d414f45c77830b29b6a22fe086079c4ad8359dde
[74e8f4a94]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/74e8f4a94adcc2da176f82ee1af22c41cfeb51b3
[9018c6514]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/9018c65146b3fa4f0e97e40bd2b07c5fd52047fa
[e419d0d53]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/e419d0d534ae8e1eb77b280504495566a75fe68c
[7d7ce3e15]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/7d7ce3e155fcec939df25b3325b9983ebbd2d457
[d57b02146]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/d57b021468b9b05e71e6f2700c0720a883333a6d
[0d7cd9529]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/0d7cd9529d7f6535a47dfced7eb62e2db68488a5
[b58df2331]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/b58df2331d608cc7213163dfc3f74b0910c81695
[a2dd92ec2]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/a2dd92ec2987ef207928b8adb9fb73807ac4b172
[62ce3ebcc]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/62ce3ebcc76276d9198bbf56f48835c0a0ee1318
[a6fc72137]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/a6fc721374d368face9c9b149d5ffd63a7792ba4
[84b301ea1]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/84b301ea19571e3dd730d1797e4e1910463cfd18
[db91e35ec]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/db91e35ec85b58099516d3b40d04706d366fb120
[2b2863686]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/2b2863686888f050ba20970994564b72b7454aeb
[06dfb7a0a]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/06dfb7a0acedf61c44106e156c2ebf05d7e3b642
[d4e785a9e]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/d4e785a9e6178cbb922e7de7871936b2701eb941
[a540bf7ef]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/a540bf7efe4771aaa7a2a5050ae439e52c2240e7
[9ff16b8dd]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/9ff16b8ddc3d1679e08751b1eb066c705b39004b
[1304f2693]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/1304f2693ed596c852d3335591efa37f71a4e405
[1eec40aa4]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/1eec40aa42fdb59c4b33993bb04704240db295b8
[cb236413c]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/cb236413c624e434800bad79e9f3e1169775ad6b
[61d9e2c1c]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/61d9e2c1c3b7bd8ec18546193ec9d81bedb1ba24
[24e765640]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/24e7656402cfdd461e2aa519fbf5d2094cc3a32c
[d584f3714]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/d584f37147ff44c8ce41c12a0a73e28ee44c0acd
[6aae08f55]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/6aae08f5566473c00091b606d9ed811941547902
[b3f3bd118]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/b3f3bd11899fef02a59b0a983f0c7d3908fe69bc
[26cfbdfa2]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/26cfbdfa21f4e1fbefe88c71209cc819a58e39f1
[2e10fcc7f]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/2e10fcc7f31024919d937dafee2f031ae40708e5
[3bd805a32]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/3bd805a3215a2c9420b42179e97b05e5f01852cf
[a60180aab]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/a60180aabf34ac73137a153675ee4fe69dd8ca36
[a52abe58e]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/a52abe58ecc5d099c870ba55c10ba82635a09b4c
[3c18602a3]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/3c18602a3f64a08c2b6043477ffc4b435861ccf4
[f2087f1f8]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/f2087f1f8d7e305d1623582114e34c426446159c
[d4f154620]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/d4f1546207f5be9c569be76e46294ab3c627866b
[6f0e6250e]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/6f0e6250e6bb840969a617d73cb00f7edd98a245
[e38b2bf96]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/e38b2bf96f42453db6c255332d99541949a6bef9
[5a940d199]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/5a940d199bdab5322b51394662cd42ea570a4122
[bfb023112]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/bfb0231120c3d05c042c2bd36d982843dfa58637
[f25d15867]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/f25d158672f0266c5295080144050be3aec32331
[dde02e38e]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/dde02e38e91496514bd013de75a7cb33f20e0b63
[6e97f1077]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/6e97f1077036b45f57238a9051ea405eaa2f8b1e
[7a2cdfd41]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/7a2cdfd41d8c923ae885151062aa52ce52704f21
[955876306]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/9558763068f94c53f64d511cec90427ec3369a8a
[172a103c9]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/172a103c98337c7bb8a999578d55d0e48ac29756
[d448dc39e]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/d448dc39e435682add932c36756d6338d47ff2a4
[0281c6644]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/0281c664411fd551b9027e695c94e076db89886a
[d731193bb]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/d731193bb9a1f37b43487331ca6394c02538e03b
[550f8989d]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/550f8989d2d32d6dc1e6f7719976ac312ac68d3a
[d1b18b453]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/d1b18b453890c3fa4a2364a7a2db8592ebc7674a
[7ef366601]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/7ef366601d3bfeac3efe3471b3355847b9f6a78c
[4d8adf325]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/4d8adf325e66f5ab02aeeab01d9067b15871264f
[cfaa45ef0]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/cfaa45ef08cf50fb5f6fef1ade65dd780a58f43c
[33ca2a192]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/33ca2a192b13ea4d2158bd5d0b1f2aede5c29fc7
[fbd7e4ad4]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/fbd7e4ad411f17d2312bf08462dc5557fd173c8f
[9c333e6af]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/9c333e6af31dd52743adb53d966465ee037e03e9
[e35048e24]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/e35048e24dbef9491bb1ecf6ea8109a2c8414607
[f8441db7f]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/f8441db7f67800c8eadaa3248c8ee536a68ff7de
[cea6a967b]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/cea6a967bd2d6b3ffad9696eecb4c55df6d924ff
[7d471d065]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/7d471d065d1fd62ee58f576d55fda5fd612f575f
[be8a52f57]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/be8a52f57789a645c05d75e954fb1ea73c10f03f
[214523863]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/2145238631310c11d8fefa88d182c6d1bb62a4e9
[a7b07ca1c]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/a7b07ca1c7adc9afcb88ea285731f378dd57dc9a
[fb9b07cd8]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/fb9b07cd86f1a7bcc090dfb8a68874be1911da4b
[1f1e9576e]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/1f1e9576e9d4bd24e35a2d213d5502d2b431abff
[42f038770]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/42f038770338719f4a6235dfb06723c5fdcd1979
[9ec130908]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/9ec1309088d4e4d7ffa47e6b1131410ed434cf36
[2ee31cf54]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/2ee31cf5431cafd2edf1a97ba7f0766c4e7b8e7a
[c9d4df30d]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/c9d4df30dc1d1a6830dfa4ab51a1503c59ac2317
[7be11a0e8]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/7be11a0e8998482d5d4b03b53d95bdeb33877413
[9a4422e42]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/9a4422e426364fc28a97b0ed6a10a2a9a9bc8c2c
[dca2f509b]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/dca2f509bc2180a6fe76103ae0908183b621a8bb
[3435a3eba]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/3435a3eba8c5590e652786715d4b9611ef224aba
[5d08a7041]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/5d08a7041733d56a84982253bc901e65e2e03cab
[6d05207e5]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/6d05207e559758e3c5d44f3ecd31d6567505d461
[f0b242b7f]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/f0b242b7f4e8318b550bd120d6b1d2524f4719de
[8d58e3489]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/8d58e3489604a8177759d1b84055927c0b18bc4b
[42dd431b9]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/42dd431b9437b18d7e22b90dd7a56e5b3986df67
[e375bfc95]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/e375bfc95428aa7c6f8df231b447c60685c426a4
[454f6dc70]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/454f6dc7086335a4b8ed487e37437286d47330b2
[5aea68b14]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/5aea68b14e771485d5b9210991a6382a93dcd154
[0f4dc5ebd]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/0f4dc5ebdd80901c6ac34d1dd695b213a27736ed
[868e244aa]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/868e244aa26fbe7bee381ccd33371e3b1dfb7ecf
[fc2cba9c0]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/fc2cba9c09c670fc996a93240ed1f616a3b3965d
[f4395ca2c]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/f4395ca2c570de26cdc98033c650e17488e55829
[beab44965]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/beab44965dcff6e2986d865b3ba2c75573dcfabd
[0e2d5ca08]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/0e2d5ca087379c12ad0c984b0f4b782861a43355
[53e3b2a44]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/53e3b2a44c3838e1209719e9ffe0f42e01deeec8
[0a5a4730e]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/0a5a4730e169c7793dae722fe2c1741fdd410d2b
[04d16a06a]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/04d16a06a67aa163191bc88aa61344e154872d5c
[0a7f6dd1d]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/0a7f6dd1d09258066d15bc7d760f56fc663fc191
[4d91af5a8]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/4d91af5a8a6adbce02dbda33b67892762e7e2ef1
[8461be48b]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/8461be48b77c4a5ebadfe91192c305bafb6e254e
[9f5b4ee7b]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/9f5b4ee7b2b01577b37db8482939f9cea45e8ac1
[2b418a92c]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/2b418a92c8a99f7ae7736aba4fda2ff6a223c395
[2054b983c]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/2054b983ca1014a867f85b3fda4829f850394420
[2730b078b]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/2730b078b6cc8bb48f925f83ad913c4fec887a0a
[495e51620]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/495e51620cb093d3fe2642eedf7524ea167a6978
[01995ec13]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/01995ec136e3418fad833e600c3eb45537d86686
[8e34f11d9]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/8e34f11d95d7b8a607ba8b591638cf57f162a586
[3baf0848b]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/3baf0848b1fef73c693709fb0a0275f17fe2d05b
[5c678603e]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/5c678603e583a7a8aa0aaf707376eecbf6324ca3
[454716799]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/454716799c523353e22ec8a93dbaff1280fe8c82
[7fc1750e6]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/7fc1750e6fc1e541d9bf24d8fd2c7cce9b9c775c
[b6ff59982]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/b6ff59982602a032e7d38b65c58e67016f37b7a7
[4e9879172]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/4e9879172ea2b3e99c231fc06299a4ed29ebab8c
[9191bfbda]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/9191bfbdaa754c36c4ce4bdd4cc1ed91c57682f7
[66cca8d2a]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/66cca8d2a732b084af275a64a3f191c6e2785506
[0c07e20b2]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/0c07e20b223e64324011ef3222739dd953bac4c5
[9abd43c87]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/9abd43c874c134a315e3b8a493cb8bf25a291729
[236d79ea7]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/236d79ea7047ac5bdb76382e29b3b1b044abe8a0
[939f2c96b]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/939f2c96b29641da8efc81628dd9021070bd9ea4
[83a3a68fd]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/83a3a68fdceadb776c7f799c7da31bedb7599a9e
[5a0f832ea]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/5a0f832eac0b96dc184ca98b2fdaeff3e4e8ba2e
[864edfb93]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/864edfb93dd6cf97d82cefab5f81fca0d14f38b9
[cf981e809]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/cf981e8091f6b615cfd7d1d38c563680160a53a0
[1dd033e00]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/1dd033e003819b11d83f43299fea98ec940fd946
[2dc5f2c3c]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/2dc5f2c3c2f5ae0da0e5c6eefd8de5bb3e2b2fdc
[b963595f5]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/b963595f52db97a41e4be74693d843491ed84dbd
[027462356]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/027462356099f204fddff501927994308701c2c3
[7df0a4ed6]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/7df0a4ed672f187db895d0e1975851b23b7e44fb
[385d75c47]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/385d75c4764d9a5bd011355bf369f2e28c74af6d
[466fc0f69]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/466fc0f69eb652c839690c27c34ef02851a158a2
[cd5b1ccc8]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/cd5b1ccc8cef10bc4d62317912ebfdce6c09b393
[bb3dbaeb5]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/bb3dbaeb537878d848d7c430026320494354d120
[4ad58760d]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/4ad58760dd635fd3f6978111fe1164459ba90f12
[8c5cbc933]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/8c5cbc9338ccaf061c59cdc4f96a88f0e9b5f180
[e989096ff]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/e989096ffd9a31fa84d10f8f09c4463fc58f5585
[8a165035e]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/8a165035e6d9f30c43af9fde1d539ec6afd94f91
[846906e53]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/846906e53e96c942f930469369e09537082a91c5
[604b0a871]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/604b0a871604ff57bcac83f36feb009622805e14
[f0e0a636b]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/f0e0a636bfdf2136b1e57371c9413d71a15254dd
[951baffff]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/951baffff2026705d381b3d55501a0b7a377c38a
[ae54c1efd]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/ae54c1efd09288908e7301860e60eeb68719cba3
[b92d7093e]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/b92d7093eab1141d72e23f4ef0451bc7abc7b8a4
[011cf95d0]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/011cf95d068716851529cb2f1d89d6f5ce717061
[04f087668]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/04f087668c3c64e5efc729e8d03cf0ecbb6fb729
[3ed177a03]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/3ed177a0390b1129d4759a0c3bbe6a3bf5979693
[6c78699ec]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/6c78699ecc9f6c43adc9aa592d7ecfa5b06d7121
[51f1a7f56]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/51f1a7f565a52c5743f34cd09d109c9598df63d1
[85117e731]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/85117e731c8b98cc287666a522b7b0abfe302ffc
[6db6ce86c]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/6db6ce86cdb76d7e488f7485a00db8f9ad52d8d3
[0b8c68823]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/0b8c688231f27d1de0fca363edead86ee7b84870
[777333bba]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/777333bba945876c4aa2ee8c02f352d86c150de6
[bbcdd0758]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/bbcdd07580f7f96825fc1a255622bf65ccfa0487
[8cffe1845]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/8cffe1845de100a2913a41c9c349caa2cc350162
[c86ba7740]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/c86ba7740c3060f9be926f9e075c4c4412aa0fd1
[f6be1a241]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/f6be1a24114a0e49c1d1d8fc38a6c1055595a63a
[e55d5c6c0]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/e55d5c6c0568fd1066f31deec3851e37150be533
[ec7191977]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/ec71919775e9d807b95ea4b23d3890fe0ab03204
[e3126be47]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/e3126be477418fe11d9af1a9e8501d2b6b6b2762
[60516d11f]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/60516d11f0f7142a9560662c1d2c4791c50a1dbd
[d88aa9845]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/d88aa9845dfd0dfe7e74087530d73e373b49c6ff
[4e6f54014]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/4e6f54014db342d958912a9a0e89e9370232e4a9
[ab83c57fd]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/ab83c57fde66ad0bb53aa1b382b39e62954eded7
[671e37abe]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/671e37abea79b4d98167561b58fc3551b5968ed6
[fce6f816f]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/fce6f816f9c50ac9a4293f0009c54fd6087a12dc
[6a1e69e73]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/6a1e69e73e09a03526f66578a1883c805eeef186
[b6f5cfd59]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/b6f5cfd598cbab73f570de4339be5bf907078446
[2cccee137]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/2cccee137373c47d32312a916856295b86663a65
[eb7dbc2b8]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/eb7dbc2b8db7a62ba1719247c66509adfd09e528
[e5c3bd0da]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/e5c3bd0da58912ce9f3c7200ea7866650294eb19
[3b698fadc]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/3b698fadca433b6d9580e261f2df0b1a00b2cbfa
[ef8ecd754]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/ef8ecd75464632e078543d5b393afdce2b7509ba
[6580e214f]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/6580e214f854a333b9013af2af7d22380861f7f7
[849017008]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/849017008c7e3938e8a71e059da56591bda971f8
[8165373bb]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/8165373bb5ab6a8334ed9baa4c21937c41ca4f92
[70ba89417]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/70ba89417d47de86859b24859044d7b5f20eb9e0
[85f738398]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/85f73839896cc8c790c307e15e3c68869480616c
[23986c78a]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/23986c78a687b73ae78e9bf82972cc1d9e6ac5b3
[ec61f4851]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/ec61f485109a637263da1d4c25baf498a3a34794
[ad0cf33b5]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/ad0cf33b5f46094c2fde08a7e23ab588ea8eb121
[915f1f98d]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/915f1f98d26d638856edaee4722bbc4e2d160b74
[d53869aed]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/d53869aedd58f00fc6b8f2bd09f089c2961a429b
[c00d1b816]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/c00d1b816c99e8492978f0ac7ae0a1ac78d693c5
[07d11c77b]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/07d11c77b812f02a49610b6490dfb92711e82e17
[35b9a8ca4]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/35b9a8ca4d31c1231e22dc4fe24b32da84898e98
[7f82e85c8]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/7f82e85c8d8cbacf149a1c54efe2d0f0a4ce44a8
[0e4b528ea]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/0e4b528eaf3ce6d920b2e4c689e53a062f684f6c
[43cdc0bee]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/43cdc0bee7c1de57c4d10ec37e5952592e17e214
[d48f1a1b0]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/d48f1a1b0a8288612e326ac3e452ef8759e1a00a
[efe909ca8]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/efe909ca85cb61b6e5f37f86aaa5df3b5b3accb6
[4e034fcdc]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/4e034fcdc2e65eb4e1cde50aa6a77526f981a2af
[5aa066aa5]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/5aa066aa51053fd37acde54e17f6ec574a296e42
[4c0525e5f]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/4c0525e5f3cc88bb4684d2e2ab347e0db16e3aa2
[e6efdf0e7]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/e6efdf0e7a87ad478a29b05619d52c18a4c82202
[2a4949c86]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/2a4949c86048109cde469c4cbcefd78d652f473f
[e8c9f2399]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/e8c9f2399980f0a466ba014fd6d4ce6c899294a1
[51daab0c1]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/51daab0c16e79f798f7a25eb5e53f9d2c6f8b4e6
[de8babeca]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/de8babecaa0018e619214809cd75669848675d78
[67762a9b9]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/67762a9b9f410dd9474e80129ef7321a59f7a44e
[62b18e024]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/62b18e024ce99a4fb3d4bc037f2537776eafc965
[b0f50aa0a]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/b0f50aa0ace6acebabff40edebcf4764cd9e3d5a
[7e063d3ac]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/7e063d3acfbc3fb3fefebb19a8e15888cdff0294
[1716921b2]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/1716921b21c285d31d0306bd1bb54933ee697d01
[6cec92b4b]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/6cec92b4baaeba2a4a8182a1c9d9ba6ef60558fa
[0057957d4]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/0057957d4a78e2a025fa4e79d5ac772f24e9cbf2
[79f940050]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/79f94005009e869761b6f48bd511b2688d4945d9
[bf425dacf]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/bf425dacfe577d20ed619f355ab64c4b145d7af6
[ba1fd3009]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/ba1fd3009ee75ba4bec11399b2c9e5d93ea23576
[7156d0a73]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/7156d0a7305c08e9ad2374c8226bdb3b1df2314f
[bde8bb573]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/bde8bb573a0f2b77337fd181f84390d6ab4863ea
[4b29d6115]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/4b29d61155089fc147bd2fefcb4744c0e6c8ddc7
[157cc593c]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/157cc593c97c259f1e2d4e68b2736cfd83e29ccb
[325196978]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/325196978c036771524c647c24b98517fee8bc38
[ea78ba06f]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/ea78ba06f1ba6234a4eb3e0db924911d55a0202f
[e5ebd83b7]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/e5ebd83b72f08eefee20704e9ee8dfe00b2563de
[02ffdffcf]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/02ffdffcf3248dca479a83ceaaf275273d1295b3
[91e26cabc]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/91e26cabc4c72698d96fbc501f9b016979c7ea6e
[b97cc74c4]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/b97cc74c494540c56d9ee3016db02c00673929e7
[37b9b20ed]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/37b9b20ed8e87093e8854568a2bcbe7354fc6177
[63a864cf2]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/63a864cf28d7d9318c7246f1e9508ad8b437f08f
[c98747e02]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/c98747e02dccf433e467b78a92038a52a352076b
[01fc8b3b8]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/01fc8b3b87fcb2c7d16f9926fd49727e5a967f3e
[db207e33c]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/db207e33c30ae31ad8dd31ad75479f472bd16f02
[55ece311b]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/55ece311b69935d7b4704d5f40219ff0b5bf8ff8
[f23e189eb]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/f23e189eb156bafe8db8799537dfc3ad5a680d53
[175fc7817]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/175fc7817da5877c4173e6b32eaf616bce9ccd6d
[71093d7f2]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/71093d7f25b00dfe3921a80c5374f9b4c0599c54
[b5b9c2ad3]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/b5b9c2ad33afec07da39bf4c29ec3824911cdc2e
[1429380d4]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/1429380d4bf4d23014ddd7583553b7676ae1d4df
[e2f28cc29]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/e2f28cc292d90fdc17b77f7a4a846c0980b575a3
[57497787c]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/57497787c2a7c25599d4f0389c4809bf2f0d0160
[a6efc4a6f]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/a6efc4a6f69a39d849cfe9e1ad62849fcd513dc5
[e61a92ced]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/e61a92ced89646409b62bbe68191128b8eb39ccf
[117760eb5]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/117760eb5072ab1ca7eaaaab8e151c4400d04d33
[54cd11ca1]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/54cd11ca1b9f42560256029c078be743608587a2
[c0e18baf1]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/c0e18baf1151288dfcb8e32586044a8874e3351c
[804dd8dae]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/804dd8dae06de140509f30fb134a08e619df7c97
[e99f1bd5a]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/e99f1bd5a7823007af4dfda731e85c922cd192e1
[047ab1ed8]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/047ab1ed83adabccd3d9a02d0e243d999e69fc94
[226008177]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/22600817799db6e635cda8bcb4787641ce65289a
[c715179bf]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/c715179bfd89a86ec9d722709c10a8d42221cbf7
[4e1e2d500]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/4e1e2d5009c05d5a886fd082acc01ccd587d3cd4
[e6656d659]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/e6656d659ccc34c0e8f2a3120ad3ed629f192cbe
[2c9483fa7]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/2c9483fa79b29bdbdbdd4e4dfbd7938c90010ddf
[058d91643]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/058d916435389b9bc189b4ad71fc40c691e1a56b
[ef45721fe]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/ef45721fe39a9ae02074e78f2a0603be9a15ea93
[14bb65045]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/14bb6504586243650a87b60de5e5c2405810a424
[58c2e07f0]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/58c2e07f07f6eccff39d9697bf164e47b435751f
[15ea532bb]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/15ea532bbebc847f569e59bca03c22a3227312ba
[7e26a43d0]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/7e26a43d082af7044d0156b90cae32bc417d8cb8
[8b058e576]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/8b058e57657d85b1b91d7d022a6973c6f0d8c301
[46fa7cd8f]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/46fa7cd8f6114b5c984c970a29a02805b80fc9df
[9fdc76ef7]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/9fdc76ef7ef89286c1d8ad3e2f80e676dfe67325
[a9cc71fa9]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/a9cc71fa963026d4908275bb1d1909e282555447
[32c0044e7]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/32c0044e7328597b6be424d046a4b16b42f78c85
[bc620535c]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/bc620535c8a3b497241641ee9797cd0db3d7e9cc
[c137a535f]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/c137a535ffc86fe664b344bcfa0e7725c1ae7da3
[d4cf8fa46]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/d4cf8fa46b9d031ba4fc784574e7f1dab6cc5c94
[f63bd84e8]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/f63bd84e859a8ae7560b2bb7dcb89315ceab1913
[1efffeb0b]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/1efffeb0b50a0432cdf8a1636788458b010588db
[fca2ad6c6]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/fca2ad6c6bd4e165223c9e49dfe978e706de311d
[d17314f2a]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/d17314f2a2d2937d46a5cb42c155c49c18d88825
[ae400e942]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/ae400e94227fb5e08a29bce36b94b0aa3d1ee25d
[e97a821e7]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/e97a821e7a30253356cee3b9ac43f3110c738141
[fe81ac0a1]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/fe81ac0a14f560fc72ed523f9c3d1711d7f4dd96
[653e7b69e]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/653e7b69ec8b4ccf9c4e60b938eba869d7607137
[189154977]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/18915497708cc7900485704d35d41eb05061776e
[60fb09f80]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/60fb09f80e56b614566994c503f324290a4f8ba8
[1a37534ce]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/1a37534ce60e197c014e19c1ead80a4d3474f4e2
[547c54327]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/547c5432792eda2e8d18782d614c84e25ad12aea
[ba286de58]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/ba286de584eb49e263cefbe2a7c8eb19bcea11b2
[c5dcf739f]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/c5dcf739f3f4c47778da0a44b8fc997d2fc9517b
[3958860e4]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/3958860e40789ebfe980cc4fac7c7d65fde25096
[bb9fe4c0a]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/bb9fe4c0aa07240f5f4ebbea40994d522b1c649d
[d39b6886a]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/d39b6886a0d8223881de0918a5286075acf0fca7
[bbce144d9]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/bbce144d979e7b897e060e7b903837c906a7b6d2
[cfea7ae29]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/cfea7ae29c2b06c40c16e73fa1751949d48d3c17
[236623c31]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/236623c311a6148d15bef048b447bd429a4197a0
[ff57f5f48]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/ff57f5f48131c9342bcd6b9bbcd1de21ee310333
[3d7e96c30]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/3d7e96c30780cd5bf87c88e1d86789465ebf1e81
[7f6b78151]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/7f6b781514b8e521097150d40fd7025bb48a835f
[558a524b3]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/558a524b3ff99f2cf13ad1db3e607f4aa84c6c83
[1f6000ce1]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/1f6000ce148070e070ee2c63bbf8bea82b6ff142
[73558abc6]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/73558abc60d92a7be0d3b3d85821acb248ce7f1d
[f7bc9d5f4]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/f7bc9d5f41d5b36b488d077039c652cf6434e641
[a0d81514b]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/a0d81514b991f6cec728a5fb8dcc4756de98fb49
[dbf132099]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/dbf1320996a6a169ed3e7c952d9b529040d594b3
[4ebcddd4f]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/4ebcddd4fde67ba315c0aa6fe3be456b7a7b28e1
[cd1ef6251]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/cd1ef62519f2ccbcb787086070785b7ed88cb6bb
[d28c7bf4a]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/d28c7bf4a0bc75c1cbc20d6f2c8efd134281a621
[507ed837e]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/507ed837e553abbd995a5cc1afb40c0054c4dcdd
[1ed52f04c]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/1ed52f04cab000d38e0fdf2c6b15e1797b7a67e5
[322cdba84]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/322cdba84b46d755c184855c44d5aa19aab4305f
[ef8d8e382]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/ef8d8e382770d86511d819f5ea2bbd827c723125
[508a93e2a]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/508a93e2a939b5ecf087d48fc016032c221b9e6f
[878bf167e]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/878bf167e0ef0dd6a96ab75783a79bddc0bae12c
[afd28c009]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/afd28c009854d4806fae76b6ce9232690a6cd928
[f07f95f75]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/f07f95f75da99f4e544456e2a776419045d2e436
[3aa831f75]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/3aa831f75442747a0fc77717586cb8469657a604
[67b388349]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/67b3883493b87b59577a60bba74e89e037350e07
[67da13fd7]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/67da13fd7109d450146384138729ca519ee98dc7
[c5b5f746a]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/c5b5f746a0fd8f2464adf05366e395ef495a210d
[d4f39fa41]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/d4f39fa41231d800502b61592d5d74ac6e70777e
[f6e9ad480]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/f6e9ad480bd396f184abf99a298bff118b1a465a
[b207d10a5]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/b207d10a549eb71dc2480cb533fe4da6c34e5128
[043de82b6]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/043de82b6e658df64fddf18c15f31aa62ffc9c18
[742c2e956]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/742c2e95640aea226e211d3e97103267207cba68
[2cb6affce]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/2cb6affce0a0528436d14cc5305dd03003bf05de
[2b5ab6956]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/2b5ab6956371fe7f5f38cb77834bb1b949fc0e7f
[bc192581d]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/bc192581d8804756756ad563f24cfcb6123014db
[ab035f1e6]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/ab035f1e6b92714fe58c36ccdbf93f9585d75e94
[c31212a57]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/c31212a57401097cbcfc844be79f13e920e0ac6c
[50abad222]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/50abad222a2cb86e4dccc3b4ecd90ad8c970c200
[ab26f84d3]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/ab26f84d3b364ef67690c6bfc513e8fc49cac743
[e91f994bd]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/e91f994bd86ef14c0621f55974dcffa50a8c28ea
[5a35983f5]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/5a35983f55223184580b3ee88b559961001b769c
[490afede2]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/490afede296f59515340262c0479f518fc428b0b
[61fa12b08]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/61fa12b08292aae04ed80257f95129cdfdc82f4b
[a490981f6]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/a490981f63cc95515cee3e98f9dfa27471ac2bec
[2bf9e91ef]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/2bf9e91efae1e160d12039e0653ba3ed6d9a0425
[14efa6672]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/14efa667292ff5ae429e5028a43f6dcd19669b23
[af430eb9d]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/af430eb9d318c315d7ebd9bd9cd560b055cbbb92
[e7f7524e9]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/e7f7524e9c65dbf4130e1166e32c727aeb77d87f
[38d2e1174]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/38d2e1174de1a456619923319c90ccd2c0be0eb2
[e6492afe6]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/e6492afe65774bba49f15a2dc7b8b801f5230cc4
[53caca357]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/53caca3576b0348239582f98325a09787868b042
[c30c1f19e]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/c30c1f19e164da02f269d673eeda0c0cd1f87985
[869589ccf]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/869589ccf5b8502599d797c3afd66967e3499b7c
[50759d617]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/50759d617814254cc6f6acc7442edf4b523d2d95
[30fc184a8]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/30fc184a82e5cfedade7889ebd3e0488356c20db
[d19cda415]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/d19cda415dbfa7018554aa5df3745ebac1d9b335
[cb7c1ba25]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/cb7c1ba25db8f75aceaf02196e6f772aaab67a91
[625ad90ca]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/625ad90ca482fe222c6a2a707a84437f11b758fd
[f8b334b8a]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/f8b334b8ae4760ed21a6656ea71e295ccc81217f
[563d2b181]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/563d2b181f78f72586cee07d4f48d176508e889f
[a4d9a5056]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/a4d9a5056d5cb0ce49b72e40c3e5278b9d129999
[bac065117]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/bac065117d615f1e9fba3e4dba3987c578e84bca
[a13304994]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/a13304994f3986251935c5f9c1b8bc72ef65dd7f
[0537732cc]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/0537732ccb2c30e865867294c5c40d66a4c84f38
[ee802b320]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/ee802b3201637d1c6d86456f7874d4523d6de735
[42f79f451]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/42f79f45151cdd38ee720d05c8c9c4c338a9346e
[d00d3c80e]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/d00d3c80eebc1b7621150d9adfe71cfe5a277dbb
[8fed68f2c]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/8fed68f2c9839592ddb3666fbeade2a498869212
[54df4de95]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/54df4de95dccb79d80268b9ffc64588580a3dd72
[27b0d3cfb]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/27b0d3cfb6f34c161cd396277da445bbb3225445
[7758a23eb]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/7758a23eb74c1de6446afb61d0621e323ac1fe1f
[104bb683f]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/104bb683fe756493dcd94acf9a9c159afa507f9e
[bbd8fe793]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/bbd8fe79398599c3247e59fa01c424a99d6e8565
[99f15c910]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/99f15c9108855a29a89c92c7efd3a2d0759a4158
[663a97174]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/663a97174ddaa9e9e62894b4fa36e224d0fd9f07
[f53d247d0]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/f53d247d0e9efc3628f6d576b2931f0983a26605
[3a7c40c93]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/3a7c40c9334b2366f4fa428ee4347addd222fd37
[49d6e0d84]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/49d6e0d8474a5c6a451151e7e6971774026e5eae
[201e60b9f]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/201e60b9f9c70a47a6bfb97f8ee38d5dc75744b9
[ee91b7ed8]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/ee91b7ed8abc5aed7028ed4b3b5784bc6d98930d
[56b101225]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/56b1012254eca172ad880176fba54c500162ea01
[1a391ff83]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/1a391ff8318ae9e0ab74170094176f22651e9892
[3da8f2102]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/3da8f2102c5703c7ad899f0416eb626c523f4409
[f3e6f172a]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/f3e6f172a4e0477c0d065be98e7d306aedd4e455
[cf384bc63]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/cf384bc6399d7f69efa644520988ad7ce057d80d
[c9dc70ae0]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/c9dc70ae0c70fe7dc6ce26441a5c12aeb05d2439
[3cd226179]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/3cd22617907735953461cbcaf25a01b7d39aaa7c
[f2840d9e4]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/f2840d9e43334d3f9f868bbf283d9c14c5f32f81
[6bc3a7f86]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/6bc3a7f864d68b689abdd58b2f7ab6ac5e4ae6e0
[efe550bab]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/efe550babd8cbfb58f7586edfe0c36073c360530
[5863aa282]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/5863aa2821328b086e929708f6ff14c75e1f8f85
[28887494f]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/28887494f0c4ff3ab347a722cc2bdda5d49edcaf
[5b9eb8d97]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/5b9eb8d97da9810707d01f8591a863952b39ad31
[976b24d84]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/976b24d84e7ee9d651aeef5a024302a59e4e767d
[c6bf8305a]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/c6bf8305accbf554dcbe5bcd650677bfbe655fd5
[134ac9d6f]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/134ac9d6fc75db60b53f25212a91735e5a4e0847
[b148e0af8]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/b148e0af862a6a4ee31c082fff008338c6ff4468
[dcdaa92c4]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/dcdaa92c48748d50ca8f9751eea7c5f0c960696e
[6df069c4f]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/6df069c4f22a6890720843a9949e9c6c07346bc5
[970d304a6]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/970d304a69630c31299225ba8c9bbf8f1562e5b6
[4f3a07989]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/4f3a0798952a0bd5b3fcbfde177e9229cea50a77
[2bcb30d61]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/2bcb30d616224090296c472ce03147d82539f6cf
[126f66f0f]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/126f66f0fee3ab02d87a467802e7b83c78b6bc9f
[cde9bd8fc]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/cde9bd8fc733cfc59cf109063447199b7b7798bb
[47be82128]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/47be82128ff3ed52b0220957161c5ba584eafc4d
[4b4ef12d6]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/4b4ef12d6f3b2af80df68017d215a9c01a2fd08b
[f50cc912e]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/f50cc912e4b8e62d0ba905b94f78717e58410d0b
[9124775aa]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/9124775aab7bca558f5c14ce75de7a02ddc9e22d
[b20fcf5c3]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/b20fcf5c3bb077775ecb4690b4fea3a177d56aad
[1bbffa2d4]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/1bbffa2d40162867a599208e19bf11c50dd937e4
[f1a30f29b]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/f1a30f29b77ab0ad336dc3d4c4908ccfcb30b2d2
[8551612c5]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/8551612c5627691ee482a76fbe3bc93e63c81c6b
[e7c77c34d]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/e7c77c34d0efeab6c9d691a7962d523dcf1381a7
[3ee3a0c77]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/3ee3a0c77c9464ebf58cbbf468fa6ab1e2cce989
[36808a139]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/36808a1397b25a7d446dcab4bc8b02faaa4ea2ff
[4d0f00114]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/4d0f001145eff7890ca2708c6fba36c567d5906d
[0bcceda40]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/0bcceda40546d126cf3cd62ccb1442dffb4270f8
[ba19896b8]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/ba19896b885ac9029d05d4ca1b82a1810bb1a6e1
[495536392]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/495536392a9e4b74173fd463658c782ad011568a
[8f9a9b1d8]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/8f9a9b1d8606473825e21184e48b1028ba43afc7
[e704655e7]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/e704655e73ad8ae8f1cc081496bebc6f3cf704ef
[f1e1113de]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/f1e1113deb407d9e594bc828f0b63c7e25165c34
[03152e42b]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/03152e42bc545a609570a802e71aab235382b1d2
[aeb7563d9]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/aeb7563d98fa31206569a66d03eb2a3c909254b0
[1968e3112]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/1968e311251ca0920849291b2752465ceffba1f1
[b127faf0b]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/b127faf0b7812f206282cb63de5af5372c91765f
[3bcc98434]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/3bcc9843431a75542739ba9b0530fcdc8997e282
[094c890ac]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/094c890ac34d5751e6e5ccfada89f09eee9f2f1d
[370fb6434]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/370fb643468d344e0c3e40853f2fcb9ee9f7a8fd
[d07ff74a8]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/d07ff74a8fd85f9806dbbfcefde1facfa4b49690
[1680b1b21]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/1680b1b210d7977303568760e526dc8f40c311e8
[ef506c160]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/ef506c16042d4b0e522a4094ec55d8bbc67affb8
[a84d9cfc4]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/a84d9cfc432c4f05f2bd55d384578dd00c8514a7
[7373014e7]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/7373014e7003de6907509fb08de01e4772ac03b9
[8aed6d25a]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/8aed6d25affdaa7ececaf12a1b62856250d0d15a
[bafac8017]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/bafac801789c3a76bc1a884c29db6de722cfe60d
[9a51612ed]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/9a51612ed50c5ddfa094d3fa01443b002245eb90
[f556bdbc4]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/f556bdbc4ffc0e91405fc18ca749248a141c87ce
[67482f749]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/67482f74967fb01e9a2d748ee152c01a996753a1
[cb3dfb632]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/cb3dfb632f7cf5485f833ad6acf2463ad6757f78
[1909eae24]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/1909eae24e66cab27e1b1118fa42c9f50611bff1
[ddd7dab36]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/ddd7dab36505de2c88021f35e92f987b7aebfcca
[afec8dba1]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/afec8dba10be652ce712575ff0fffd5b74551d50
[c33425648]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/c334256489c1adbabd43e285bc44681963de0fa2
[c886a5c11]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/c886a5c11b743f97a36351e10df5c4ec5be0bf4a
[eb83f2fe8]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/eb83f2fe812d720ac2e74ebca4b25cbe92a127fb
[013259f60]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/013259f60b930498a9c9285a593912756faf25a6
[3ef8cec66]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/3ef8cec66bb5db184891ed0b610cdba1432dc16b
[1215351ce]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/1215351cede804ad85d7ec053240db66b0ff37c2
[1809a3a97]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/1809a3a97b2feed6e7e419ad769d3a39106a3e00
[2bd7380fd]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/2bd7380fd4417ff75092fb9a8a7ab8ec0b087a2c
[e68d6e7f2]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/e68d6e7f2f2ba2e01c3fd0e125089f63d1856890
[9a3a9f3e2]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/9a3a9f3e2827d27ad1e71a2af0e2a52850b1ab73
[191cc4373]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/191cc4373fe5bbc73538995ffdcac07dcf329108
[c5906b0b4]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/c5906b0b4f5f332a9ac4e48df7a06d3fff750a7d
[bd93d7050]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/bd93d7050b9ab605c3e9e88461b1f73fa7c25c71
[fdd1c39d5]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/fdd1c39d5fb6d370edec0178e6c2e1359d5dc530
[955fab965]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/955fab9659bb2067d0876ccb67ce139588c802ee
[f6c3c19a6]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/f6c3c19a6b9d22250c41bd7b6a22317bf6751f93
[553c91843]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/553c91843f7aa2246564dbffe23b0819bafc5651
[78b3697f3]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/78b3697f30c5612133b0175da29e363be520fbb7
[de5bb8f52]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/de5bb8f5220074f06b674b70283a31763f548cf9
[8d2260ffe]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/8d2260ffe04b3ac6409b4750e36e776e3c18ed05
[fdc47b24b]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/fdc47b24b5f54512b12c8a33cc0b24016e1e4246
[a10d787c0]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/a10d787c016220663f4319a8916d6cb8054e8982
[f39dc92b2]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/f39dc92b29bbce10e6eeb8c0ede656664dff1d8d
[c85b0bc5f]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/c85b0bc5fa852b47a425a06f7e52c894f4e9a337
[6cc64948f]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/6cc64948f3d65cd350c1d54b22f8983d00640fc7
[1414cfc4c]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/1414cfc4c5515ce7bf8c3bd0f66546401f934ac1
[0da363e8e]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/0da363e8e06515f95a697d4a184917e010966451
[114bfaeca]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/114bfaeca0c63adf9833bacd22b3df7dfe07ecf4
[886df33b7]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/886df33b734d7bf40d8ecf6eb062edfc00b02b0b
[034cfaa74]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/034cfaa742411bcf1f668cb41296bc9581419265
[10293dcb3]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/10293dcb37561fa1ea37aa1b8c3f1a25553d5703
[4745c2d73]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/4745c2d73732267a609c0f47b8e115fa21e524d6
[484cb3bcd]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/484cb3bcda3c93d0b3967820407af74f7ee00aac
[aa7763439]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/aa776343998001703fdfc017e2e829d4065d4aae
[f4d839495]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/f4d8394953df419d039513975857f9bfd26f2e5d
[0190e154b]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/0190e154b4d5a0c5b52f61e6e800cdc6aba7cafa
[0ccde741e]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/0ccde741ec97c568c45d8b4d247ea4fb9ff8b834
[46f1426d3]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/46f1426d350feda09b4ceb8f40e0c4a302c76dad
[b15a5cafc]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/b15a5cafc24e8c17d5a6cc94acc9a2a88bad3d12
[a591add4e]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/a591add4ebf7133e796ce6617dff5ea80cc2ebb2
[b2c69c64b]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/b2c69c64ba4c4d0c26d200096960152737c3c22a
[9f6d39a3c]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/9f6d39a3cce2de63ee32b40f6cca8e9011cb3b56
[b8dfd7d3a]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/b8dfd7d3ae0b70e4e8c1d74661575700a3f01c6c
[52996a7bb]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/52996a7bbfc654c80a4b9bb4f3fb714e1549e2c2
[51fb0fe4e]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/51fb0fe4ee85aa693bd9f824899bd0374d92fd2e
[e369a104d]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/e369a104df0fb68dd7e877c693ced9acbe4323f2
[ae22766bc]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/ae22766bc57c2e9a9c75878f420ae606b4ce98be
[54623bd35]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/54623bd354304ec30e1ef017a1573f50765f5c1a
[0bf43ea38]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/0bf43ea38f103db2e51af10ddef7ab55499f25eb
[5c6b5eb53]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/5c6b5eb5344e295da67a726594d20c6f5b3acdb1
[732724cf1]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/732724cf19b2821e4d8ff287355aa45bdd0102f5
[3f97a6c38]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/3f97a6c3884a07ebfaef5b5201ccfaab14eb1957
[c528379b5]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/c528379b55d9b9aa2f4df5cd16371bedf9aad5b8
[ebf87de6d]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/ebf87de6ddf74ee96cef592f52971d6187f17203
[87bef5815]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/87bef58157aa1c860261ff6a876be57ac60a3a59
[d680a0ea8]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/d680a0ea885d186a39e14c82904a51f8e4d0030a
[57c8c8d1e]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/57c8c8d1e73554d4d4f7ab300fd6f8a19d3c4078
[49e7d8900]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/49e7d89009567054848c60ec75d1f5961ee4f29a
[96a409564]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/96a409564ba1782e16a67f9344488df9069d2b7c
[4df612cad]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/4df612cadaea85979729cdb6d716eb8b5e339e13
[4d75df2e4]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/4d75df2e4e58d3befec2df55f2b599fea9fce192
[1189b745d]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/1189b745dd293abc0c1598771100ebaed5deeae9
[bf256e1f5]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/bf256e1f55f03162086cae90279cb8aa11f3a8d2
[ffd2429f9]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/ffd2429f95ba7f49933da3634e737cde4dca4a40
[f799a3909]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/f799a3909edfe45491a47a4808e9d6f335c27290
[e08298e15]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/e08298e156da7e2da0ba91531602043089cbacb6
[031789922]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/0317899226cb05a538af5571661e8d5d55116f24
[490f308d8]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/490f308d8a2334a1e18b70f4a4ff56e73a9db822
[a61d16a3b]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/a61d16a3b4f5561098ec5cf7068559eeb6577c88
[752d7ea32]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/752d7ea32984514111577b7dc400ab92633d3991
[662cf3ef8]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/662cf3ef8a06e869b08117232fd8ec87668fca16
[4e3c02f56]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/4e3c02f5637643720bb3207b3d2eff6237f089a3
[cdc184e4a]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/cdc184e4a19e1f6f347b8c7134acb009fbbe6515
[9dda702bf]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/9dda702bfeb6f2dc0448a67be97752158d750dbe
[b81f4f538]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/b81f4f5380f9882bad29852ab9e786d17268c269
[84dc81e91]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/84dc81e91144fb5eba89ed86194493231a8b28dc
[c4c16a491]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/c4c16a4912a92403bd19b183c9e42a0c7e6dc7e2
[c2d64bd55]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/c2d64bd555a4e6c639b96816950cd4dcb89a45a2
[072a9be87]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/072a9be8736064d73519551ae7fd6903da04ec32
[6c1f1bbd2]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/6c1f1bbd23d2bf652e024d0f5a141d689cadcbed
[ee8c2bb4b]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/ee8c2bb4b96e1399f1c7df03ec0c6daa673f5021
[c728b6d7b]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/c728b6d7b68ece111cf16b56352ec8b0277f374b
[b8da38622]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/b8da38622859e1b27048afb1b834fbaf142b4c96
[939b49729]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/939b497294ff2c9375df701e53c294346b556475
[90e00a031]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/90e00a031c18c639d9f875ed4cbb173a5defe700
[a4f19857e]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/a4f19857eacc09ff85afb2060436f67ea46833fc
[afd0586c6]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/afd0586c6175dd3026fa04004a0fefe90ac70182
[fbdfced38]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/fbdfced38a02ecbe09d2cc30c8038f5036cce545
[b5746f9e9]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/b5746f9e9ce14f4dd1478fa899eca57ab7e317b8
[1eb23db5c]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/1eb23db5c1cd8924fd49c639cb1e428d5631f9b9
[46fb749e0]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/46fb749e06588b3c0851208578c8dbec8c4494cf
[5c672c158]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/5c672c158a22b97d0138f0f2b2318b5834e9a2ff
[643f7a8c0]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/643f7a8c0c1e6992ed042209b5633baf75b998d4
[e7a82f5da]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/e7a82f5da90da2be25b118c4d8f2dbaf34413e88
[a797b373a]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/a797b373a99279cd40a2e261b0b4af5524939ece
[a8ce06622]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/a8ce06622189127dad76c6742848ea6526b190c2
[c2841e083]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/c2841e083141e894682c9e7a9fdd4dc1e2513fd7
[6c60e49db]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/6c60e49db659f76c77fa1d811d3f66d3eb64da80
[a194ef188]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/a194ef188e3748b79979b83790854a21ca0f7a44
[b7adefd5e]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/b7adefd5e632beb59e922df941b74b69223bd592
[ed122d8ab]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/ed122d8ab47354be9715e70f41dfa8bae78e4dee
[6e7430a5a]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/6e7430a5a6de68777ef02d43a3b67adc2dd538d9
[e4b56abe3]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/e4b56abe3ce6c101b767a91de97339f524a8d369
[a73939db6]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/a73939db60698cc3be18ec1710c663b1c8bbaf2e
[5d0ccd291]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/5d0ccd2917a197c643fe1444057f58a7899e2f04
[04cd5a5d1]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/04cd5a5d13290ec712fbabf59e4106b0b439c3d0
[fd51d489b]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/fd51d489b640b889fe456ccfd1cea5503fe416b1
[90e702794]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/90e70279411371b465440f08c33d43d30fd31242
[ca7aefc5e]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/ca7aefc5e3b1d437828ff7c9116b2fa467b69124
[73b634b74]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/73b634b74e295e63e25e4dab14842a17dc4a7524
[451f8e3c5]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/451f8e3c5c395206bb9a05a76f2c5525d5c435d8
[7ce2083f6]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/7ce2083f6b005f33063e3659261137c691dc27a7
[6db9450f6]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/6db9450f6b4f066f96039a928cb37d8b7c21d123
[d3900ac4c]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/d3900ac4c62fbbe9d67d3112f90758b4b7bf9392
[c41b67627]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/c41b67627441506e9326447063c25260add1ad2d
[0fb292822]: https://github.com/Mapkov2/MidnightSimpleUnitFrames/commit/0fb2928228d9fbbfd6af444db922acc9f4c31586
