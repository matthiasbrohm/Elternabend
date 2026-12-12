-- Taktikbilder: Bilder als TGA im Ordner Taktik/ (Breite und Höhe Zweierpotenzen).
-- Die Barrow-Deeps-Bilder sind eigene Zeichnungen (Quelle: SVG in der Taktik-Werkstatt).
-- Achtung: Taktik-Werkstatt/taktik-bilder.py schreibt diese Datei neu – vorher die Zeilen
-- der Barrow-Bilder in taktiken.txt ergänzen, sonst fallen sie heraus.
local _, ns = ...

ns.TACTICS = {
    { id = "barrow-chillhowl", raid = "Barrow Deeps", boss = "Chillhowl", file = "Taktik\\barrow-1-chillhowl",
      width = 1024, height = 512, texWidth = 1024, texHeight = 512,
      text = "5 m Abstand, Schneeball ausweichen, beim Heranziehen weglaufen, Tankwechsel bei ca. 10 Stapeln." },
    { id = "barrow-tangleclaw", raid = "Barrow Deeps", boss = "Elder Tangleclaw", file = "Taktik\\barrow-2-tangleclaw",
      width = 1024, height = 512, texWidth = 1024, texHeight = 512,
      text = "Totems einzeln: Feuer, Wind, Wasser, Erde. Wasserblase erst nach dem Totem zerschlagen. Bei 30 % alle vier – Cooldowns." },
    { id = "barrow-khalith", raid = "Barrow Deeps", boss = "Khalith & Arrax", file = "Taktik\\barrow-3-khalith",
      width = 1024, height = 512, texWidth = 1024, texHeight = 512,
      text = "Nur Arrax tanken. Wer fixiert ist, läuft im Kreis um Arrax. Khalith verlangsamen, beide zusammen töten." },
    { id = "barrow-amethrax", raid = "Barrow Deeps", boss = "Amethrax", file = "Taktik\\barrow-4-amethrax",
      width = 1024, height = 512, texWidth = 1024, texHeight = 512,
      text = "Tank mit dem Rücken zur Wand, alle hinter dem Boss. Abspotten nach jedem Crystal Breaker, weg von den Kristallen." },
    { id = "barrow-well", raid = "Barrow Deeps", boss = "Well of Sorrow", file = "Taktik\\barrow-5-well",
      width = 1024, height = 512, texWidth = 1024, texHeight = 512,
      text = "4 Minuten bis Enrage. Locker verteilen, Stapel in den Pfützen abbauen, unter 30 % alles zünden." },
}
