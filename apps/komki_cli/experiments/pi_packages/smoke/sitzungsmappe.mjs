/**
 * Long council meeting folder for task 10 (Ticket #719), generated
 * deterministically from the agenda below. The expected answers are
 * derived from the same data (expectedAnswers), so fixture and grader
 * cannot drift apart.
 *
 * Alles hier ist frei erfunden: Musterstadt, Vorlagen, Beträge, Fristen.
 *
 * The document is long on purpose (about 110 KB): pi's read tool returns
 * at most 50 KB per call, so the model has to page through it with offset.
 * The facts the questions ask for sit in all parts of the document. Filler
 * sentences carry no digits, amounts or deadlines, so they never compete
 * with the facts.
 */

/**
 * One agenda item. `auszahlungen` are the outflows of the section
 * "Finanzielle Auswirkungen" as [year, budget line, euros, display text];
 * `frist` is [ISO date, sentence]; `beschluss` is null for items that are
 * only taken note of; `abweichend` holds the deviating recommendation of
 * the preparing committee.
 */
const TOPS = [
  {
    titel: "Genehmigung der Niederschrift der Sitzung vom 11.11.2026",
    fachbereich: "das Hauptamt",
    kern: "Die Niederschrift der Sitzung vom 11.11.2026 wurde allen Mitgliedern des Stadtrats mit der Einladung übersandt.",
    beschluss: "Der Stadtrat genehmigt die Niederschrift der Sitzung vom 11.11.2026.",
  },
  {
    titel: "Ersatzbeschaffung eines Löschgruppenfahrzeugs LF 10 für die Freiwillige Feuerwehr",
    fachbereich: "das Ordnungsamt",
    kern: "Das Löschgruppenfahrzeug der Feuerwache Nord ist nach Auskunft des Kommandanten nicht mehr wirtschaftlich instand zu setzen. Der Feuerwehrbedarfsplan sieht ein gleichwertiges Ersatzfahrzeug vor.",
    frist: ["2027-01-15", "Damit die Förderfrist gewahrt bleibt, muss die Ausschreibung bis zum 15. Januar 2027 veröffentlicht werden."],
    auszahlungen: [[2027, "1.1300.9350", 385000, "385.000 €"]],
    ausschuss: "Der Hauptausschuss hat der Vorlage in seiner Sitzung am 25.11.2026 einstimmig zugestimmt.",
    beschluss: "Der Stadtrat beschließt die Ersatzbeschaffung eines Löschgruppenfahrzeugs LF 10 und beauftragt die Verwaltung mit der Ausschreibung.",
  },
  {
    titel: "Bericht zur Haushaltslage zum 30.09.2026",
    fachbereich: "die Kämmerei",
    kern: "Die Kämmerei berichtet über den Haushaltsvollzug. Bis zum Jahresende rechnet sie mit Mehrausgaben von 240.000 € gegenüber dem Plan, vor allem bei den Energiekosten. Für das Haushaltsjahr 2027 erwartet sie nach derzeitigem Stand ein Defizit von 1,2 Mio. €, das im Entwurf des Haushaltsplans auszugleichen ist.",
    keineFinanzen: "Keine. Der Bericht dient der Information des Stadtrats.",
    beschluss: null,
    kenntnis: "Der Stadtrat nimmt den Bericht zur Haushaltslage zur Kenntnis.",
  },
  {
    titel: "Benennung einer Straße im Baugebiet „Lerchenfeld“",
    fachbereich: "das Bauamt",
    kern: "Im Baugebiet „Lerchenfeld“ ist eine neue Erschließungsstraße entstanden. Der Heimatverein hat vorgeschlagen, sie nach der früheren Flurbezeichnung „Am Lerchenbühl“ zu benennen.",
    beschluss: "Der Stadtrat benennt die Erschließungsstraße im Baugebiet „Lerchenfeld“ in „Am Lerchenbühl“.",
  },
  {
    titel: "Sanierung der Gehwege in der Bahnhofstraße, 2. Bauabschnitt",
    fachbereich: "das Tiefbauamt",
    kern: "Der zweite Bauabschnitt umfasst die Gehwege zwischen Rathausplatz und Postplatz. Die Arbeiten sollen sich an den ersten Bauabschnitt anschließen.",
    auszahlungen: [
      [2027, "1.6300.9500", 100000, "100.000 €"],
      [2028, "1.6300.9500", 260000, "260.000 €"],
    ],
    ausschuss: "Der Bauausschuss hat der Vorlage in seiner Sitzung am 18.11.2026 zugestimmt.",
    beschluss: "Der Stadtrat beschließt die Sanierung der Gehwege in der Bahnhofstraße im zweiten Bauabschnitt.",
  },
  {
    titel: "Zuschuss an den TSV Musterstadt für eine LED-Flutlichtanlage",
    fachbereich: "das Amt für Sport und Kultur",
    kern: "Der TSV Musterstadt will die Flutlichtanlage seines Hauptplatzes auf LED umrüsten. Der Verein beantragt einen städtischen Zuschuss, der zugleich Voraussetzung für die Förderung durch den Landessportverband ist.",
    frist: ["2027-01-31", "Der Förderantrag des Vereins beim Landessportverband muss bis zum 31.01.2027 eingereicht sein; er setzt den Beschluss über den städtischen Zuschuss voraus."],
    auszahlungen: [[2027, "1.5500.7000", 120000, "0,12 Mio. €"]],
    ausschuss: "Der Hauptausschuss hat der Vorlage in seiner Sitzung am 25.11.2026 zugestimmt.",
    beschluss: "Der Stadtrat gewährt dem TSV Musterstadt einen Zuschuss für die Umrüstung der Flutlichtanlage auf LED.",
  },
  {
    titel: "Änderung der Geschäftsordnung des Stadtrats: Übertragung der Sitzungen im Internet",
    fachbereich: "das Hauptamt",
    kern: "Mehrere Fraktionen haben angeregt, die öffentlichen Sitzungen des Stadtrats im Internet zu übertragen. Die Geschäftsordnung soll dafür eine Regelung erhalten, nach der Mitglieder der Übertragung ihrer Redebeiträge widersprechen können.",
    beschluss: "Der Stadtrat ändert die Geschäftsordnung entsprechend der Anlage.",
  },
  {
    titel: "Bebauungsplan Nr. 47 „Am Mühlbach“: Aufstellungsbeschluss",
    fachbereich: "das Stadtplanungsamt",
    kern: "Für die Flächen nördlich des Mühlbachs soll ein Bebauungsplan aufgestellt werden, um dort Wohnbebauung zu ermöglichen. Das Plangebiet umfasst nach dem Vorschlag der Verwaltung auch die Flurstücke 112 und 113.",
    auszahlungen: [[2027, "1.6100.6550", 45000, "45 T€"]],
    ausschuss: "Der Bauausschuss hat in seiner Sitzung am 18.11.2026 abweichend von der Verwaltung empfohlen, das Plangebiet um die Flurstücke 112 und 113 zu verkleinern.",
    beschluss: "Der Stadtrat beschließt die Aufstellung des Bebauungsplans Nr. 47 „Am Mühlbach“ für das in der Anlage dargestellte Gebiet.",
  },
  {
    titel: "Beschaffung von Tablets für die Grundschulen",
    fachbereich: "das Schulamt",
    kern: "Die beiden Grundschulen sollen für den Unterricht je einen Klassensatz Tablets erhalten. Die Beschaffung wird aus zwei Haushaltsstellen finanziert, weil sie zum Teil über den Digitalpakt gefördert wird.",
    frist: ["2027-02-01", "Die Mittel aus dem Digitalpakt müssen bis zum 01.02.2027 abgerufen werden."],
    auszahlungen: [
      [2027, "1.2110.9350", 60000, "60.000 €"],
      [2027, "1.2120.9350", 55000, "55.000 €"],
    ],
    ausschuss: "Der Schulausschuss hat der Vorlage in seiner Sitzung am 20.11.2026 zugestimmt.",
    beschluss: "Der Stadtrat beschließt die Beschaffung von Tablets für die Grundschulen.",
  },
  {
    titel: "Annahme von Spenden",
    fachbereich: "die Kämmerei",
    kern: "Der Stadt sind seit der letzten Sitzung mehrere Spenden zugegangen, unter anderem für die Jugendarbeit und für die Stadtbücherei. Über die Annahme entscheidet nach der Gemeindeordnung der Stadtrat. Die Spenden betragen zusammen 4.350 €.",
    keineFinanzen: "Keine Auszahlungen. Die Spenden fließen dem Haushalt als Erträge zu.",
    beschluss: "Der Stadtrat nimmt die in der Anlage aufgeführten Spenden an.",
  },
  {
    titel: "Jahresbericht des Klimaschutzmanagements 2026",
    fachbereich: "das Klimaschutzmanagement",
    kern: "Das Klimaschutzmanagement berichtet über die Umsetzung des Klimaschutzkonzepts im laufenden Jahr. Die im Bericht genannten Maßnahmen werden, soweit sie Geld kosten, in eigenen Vorlagen beraten.",
    keineFinanzen: "Keine. Der Bericht dient der Information des Stadtrats.",
    beschluss: null,
    kenntnis: "Der Stadtrat nimmt den Jahresbericht des Klimaschutzmanagements zur Kenntnis.",
  },
  {
    titel: "Neufassung der Gebührensatzung für die städtischen Kindertagesstätten",
    fachbereich: "das Amt für Jugend und Familie",
    kern: "Die Gebühren der städtischen Kindertagesstätten sollen an die gestiegenen Personalkosten angepasst werden. Die Verwaltung rechnet für 2027 mit Mehrerträgen von rund 85.000 €.",
    frist: ["2026-12-20", "Damit die Satzung am 01.01.2027 in Kraft treten kann, muss sie bis spätestens 20.12.2026 bekannt gemacht werden."],
    keineFinanzen: "Keine Auszahlungen. Die Mehrerträge sind im Entwurf des Haushaltsplans 2027 berücksichtigt.",
    ausschuss: "Der Jugendhilfeausschuss hat der Vorlage in seiner Sitzung am 19.11.2026 zugestimmt.",
    beschluss: "Der Stadtrat beschließt die Neufassung der Gebührensatzung für die städtischen Kindertagesstätten.",
  },
  {
    titel: "Erwerb des Grundstücks Flurstück 845 für die Erweiterung des Bauhofs",
    fachbereich: "die Liegenschaftsverwaltung",
    kern: "Der Bauhof benötigt zusätzliche Lagerflächen. Das angrenzende Grundstück Flurstück 845 steht zum Verkauf. Die Verwaltung hat mit dem Eigentümer einen Kaufpreis verhandelt.",
    auszahlungen: [[2027, "1.7700.9320", 640000, "640.000 €"]],
    ausschuss: "Der Hauptausschuss hat in seiner Sitzung am 25.11.2026 abweichend von der Verwaltung empfohlen, den Kaufpreis auf höchstens 600.000 € zu begrenzen und nachzuverhandeln.",
    beschluss: "Der Stadtrat beschließt den Erwerb des Grundstücks Flurstück 845 zu dem in der Anlage genannten Kaufpreis.",
  },
  {
    titel: "Bestellung der Wahlleitung für die Kommunalwahl 2028",
    fachbereich: "das Wahlamt",
    kern: "Für die Kommunalwahl im Jahr 2028 sind eine Wahlleiterin oder ein Wahlleiter und eine Stellvertretung zu bestellen.",
    frist: ["2026-12-31", "Die Bestellung muss nach dem Kommunalwahlgesetz bis zum 31.12.2026 erfolgen."],
    beschluss: "Der Stadtrat bestellt die in der Anlage genannten Personen zur Wahlleitung und zu ihrer Stellvertretung.",
  },
  {
    titel: "Sanierung der Fenster im Rathaus",
    fachbereich: "das Hochbauamt",
    kern: "Die Fenster im Altbau des Rathauses sind undicht. Die Sanierung soll in zwei Jahresabschnitten erfolgen, damit der Dienstbetrieb weiterlaufen kann.",
    auszahlungen: [
      [2027, "1.0600.9500", 95000, "95.000 €"],
      [2028, "1.0600.9500", 310000, "310.000 €"],
    ],
    ausschuss: "Der Bauausschuss hat der Vorlage in seiner Sitzung am 18.11.2026 zugestimmt.",
    beschluss: "Der Stadtrat beschließt die Sanierung der Fenster im Rathaus in zwei Abschnitten.",
  },
  {
    titel: "Sachstandsbericht zur Bürgerbeteiligung „Zukunft Innenstadt“",
    fachbereich: "das Stadtplanungsamt",
    kern: "Die Verwaltung berichtet über die bisherigen Werkstätten der Bürgerbeteiligung „Zukunft Innenstadt“. Ein Ergebnisbericht mit Empfehlungen folgt nach Abschluss der Beteiligung.",
    keineFinanzen: "Keine. Der Bericht dient der Information des Stadtrats.",
    beschluss: null,
    kenntnis: "Der Stadtrat nimmt den Sachstandsbericht zur Kenntnis.",
  },
  {
    titel: "Vorschlagsliste für die Wahl der Schöffinnen und Schöffen",
    fachbereich: "das Hauptamt",
    kern: "Die Stadt hat für die nächste Amtsperiode eine Vorschlagsliste für die Wahl der Schöffinnen und Schöffen aufzustellen. Die Bewerbungen sind in der Anlage zusammengestellt.",
    beschluss: "Der Stadtrat stellt die Vorschlagsliste entsprechend der Anlage auf.",
  },
  {
    titel: "Neubau eines Radwegs im Mühlbachtal",
    fachbereich: "das Tiefbauamt",
    kern: "Zwischen dem Ortsteil Mühlbach und der Kernstadt fehlt eine sichere Radverbindung. Die Verwaltung schlägt einen Radweg entlang des Talwegs vor.",
    frist: ["2027-03-15", "Der Förderantrag beim Land ist bis zum 15.03.2027 zu stellen."],
    auszahlungen: [
      [2027, "1.6300.9510", 210000, "210 T€"],
      [2028, "1.6300.9510", 1140000, "1,14 Mio. €"],
    ],
    ausschuss: "Der Bauausschuss hat der Vorlage in seiner Sitzung am 18.11.2026 zugestimmt.",
    beschluss: "Der Stadtrat beschließt den Neubau des Radwegs im Mühlbachtal und beauftragt die Verwaltung, den Förderantrag zu stellen.",
  },
  {
    titel: "Vereinbarung mit dem Landkreis über die Schülerbeförderung",
    fachbereich: "das Schulamt",
    kern: "Der Landkreis bietet an, die Schülerbeförderung der Grundschulen in seinen Linienverkehr zu übernehmen. Die bisherigen Kosten der Stadt übernimmt künftig der Landkreis, die Vereinbarung ist für die Stadt kostenneutral.",
    keineFinanzen: "Keine. Die Vereinbarung ist kostenneutral.",
    beschluss: "Der Stadtrat stimmt der Vereinbarung mit dem Landkreis über die Schülerbeförderung zu.",
  },
  {
    titel: "Anschaffung eines Winterdienstfahrzeugs für den Bauhof",
    fachbereich: "der Bauhof",
    kern: "Das älteste Winterdienstfahrzeug des Bauhofs ist ausgefallen. Die Verwaltung schlägt vor, ein neues Fahrzeug mit Streuautomat zu beschaffen.",
    auszahlungen: [[2027, "1.7710.9350", 148500, "148.500 €"]],
    ausschuss: "Der Bauausschuss hat in seiner Sitzung am 18.11.2026 abweichend von der Verwaltung empfohlen, zunächst die Beschaffung eines gebrauchten Fahrzeugs zu prüfen.",
    beschluss: "Der Stadtrat beschließt die Anschaffung eines neuen Winterdienstfahrzeugs für den Bauhof.",
  },
  {
    titel: "Verlängerung des Mietvertrags für den Jugendtreff",
    fachbereich: "das Amt für Jugend und Familie",
    kern: "Der Mietvertrag für die Räume des Jugendtreffs in der Schillerstraße läuft aus. Der Vermieter bietet eine Verlängerung um drei Jahre zu unveränderten Bedingungen an.",
    auszahlungen: [[2027, "1.4600.5310", 18600, "18.600 €"]],
    ausschuss: "Der Jugendhilfeausschuss hat der Vorlage in seiner Sitzung am 19.11.2026 zugestimmt.",
    beschluss: "Der Stadtrat stimmt der Verlängerung des Mietvertrags für den Jugendtreff zu.",
  },
  {
    titel: "Satzung über die Erhebung einer Zweitwohnungsteuer",
    fachbereich: "die Kämmerei",
    kern: "Die Stadt erhebt bisher keine Zweitwohnungsteuer. Die Verwaltung schlägt eine Satzung nach dem Vorbild der Nachbargemeinden vor.",
    keineFinanzen: "Keine Auszahlungen. Die Steuer führt zu Erträgen, deren Höhe noch nicht abzuschätzen ist.",
    ausschuss: "Der Hauptausschuss hat der Vorlage in seiner Sitzung am 25.11.2026 zugestimmt.",
    beschluss: "Der Stadtrat beschließt die Satzung über die Erhebung einer Zweitwohnungsteuer.",
  },
  {
    titel: "Antrag der Fraktion Bürgerliste: Prüfauftrag für öffentliche Trinkbrunnen",
    fachbereich: "das Tiefbauamt",
    kern: "Die Fraktion Bürgerliste beantragt, die Verwaltung mit der Prüfung zu beauftragen, an welchen Plätzen öffentliche Trinkbrunnen aufgestellt werden können.",
    keineFinanzen: "Keine. Die Prüfung erfolgt mit dem vorhandenen Personal.",
    beschluss: "Der Stadtrat beauftragt die Verwaltung, Standorte für öffentliche Trinkbrunnen zu prüfen.",
  },
  {
    titel: "Bekanntgaben und Anfragen",
    fachbereich: "die Erste Bürgermeisterin",
    kern: "Die Erste Bürgermeisterin gibt Termine und Informationen aus der Verwaltung bekannt. Anschließend können die Mitglieder des Stadtrats Anfragen stellen.",
    keineFinanzen: "Keine.",
    beschluss: null,
    bekanntgabe: true,
  },
];

// Filler pools per section. No digits, amounts, dates or deadlines.
const POOL = {
  sachverhalt: [
    "Die Verwaltung hat den Sachstand in den vergangenen Monaten mit den beteiligten Stellen abgestimmt.",
    "Dabei wurden die Belange der Anliegerinnen und Anlieger sowie der betroffenen Träger öffentlicher Belange einbezogen.",
    "Im Rahmen der Vorbereitung hat {fb} mehrere Varianten untersucht und gegeneinander abgewogen.",
    "Die gewählte Lösung berücksichtigt die Anforderungen an Wirtschaftlichkeit, Nachhaltigkeit und Barrierefreiheit gleichermaßen.",
    "Auswirkungen auf andere laufende Vorhaben der Stadt sind nach derzeitigem Kenntnisstand nicht zu erwarten.",
    "Die Verwaltung weist darauf hin, dass sich im weiteren Verfahren noch Änderungen im Detail ergeben können.",
    "Über wesentliche Abweichungen wird der Stadtrat rechtzeitig unterrichtet.",
    "Die personellen Kapazitäten für die Umsetzung sind im Stellenplan berücksichtigt.",
    "Das Vorhaben fügt sich in die Ziele des Stadtentwicklungskonzepts ein.",
    "Im Vorfeld fanden mehrere Gespräche mit den unmittelbar Betroffenen statt, deren Ergebnisse in die vorliegende Fassung eingeflossen sind.",
    "Mögliche Risiken liegen vor allem in Preissteigerungen und Lieferzeiten; sie werden durch eine sorgfältige Ausschreibung und Terminplanung begrenzt.",
    "Die Zusammenarbeit mit den beauftragten Büros verläuft planmäßig.",
    "Ein Ortstermin hat stattgefunden, bei dem sich die Beteiligten ein Bild von der Situation vor Ort gemacht haben.",
    "Die Unterlagen können im Ratsinformationssystem eingesehen werden; für Rückfragen steht {fb} zur Verfügung.",
    "Die Ausgangslage hat sich seit der letzten Befassung des Stadtrats nicht grundlegend verändert.",
    "Die Fachstellen der Verwaltung haben die Planung aus ihrer jeweiligen Sicht geprüft und Hinweise gegeben, die eingearbeitet wurden.",
    "Eine externe Beratung wurde nur in dem Umfang hinzugezogen, in dem eigenes Fachwissen nicht vorhanden ist.",
    "Die Verwaltung hat sich an den Erfahrungen vergleichbarer Städte orientiert und dort nachgefragt.",
    "Der Zeitplan berücksichtigt die üblichen Abläufe von Ausschreibung, Vergabe und Ausführung.",
    "Soweit Leistungen Dritter erforderlich sind, werden sie im Wettbewerb vergeben.",
    "Die Vorlage wurde mit der Kämmerei und dem Rechnungsprüfungsamt abgestimmt.",
    "Nach Abschluss wird die Verwaltung dem Stadtrat über das Ergebnis berichten.",
  ],
  recht: [
    "Die Zuständigkeit des Stadtrats ergibt sich aus der Gemeindeordnung und der Hauptsatzung der Stadt.",
    "Die rechtlichen Rahmenbedingungen ergeben sich aus den einschlägigen Fachgesetzen; die Rechtsaufsicht wurde frühzeitig eingebunden.",
    "Die Vergabe von Leistungen richtet sich nach den vergaberechtlichen Bestimmungen.",
    "Belange des Denkmalschutzes sind nach Auskunft der Unteren Denkmalschutzbehörde nicht berührt.",
    "Eine Umweltprüfung ist für diesen Verfahrensschritt nicht erforderlich.",
    "Der Datenschutzbeauftragte wurde beteiligt, soweit personenbezogene Daten betroffen sind.",
    "Die Verwaltung hält die vorgeschlagene Vorgehensweise rechtlich für zulässig und sachgerecht.",
    "Haftungsfragen wurden mit dem kommunalen Versicherer geklärt.",
    "Satzungsrechtliche Regelungen sind von dem Vorhaben nicht betroffen.",
    "Die Grundsätze der Wirtschaftlichkeit und Sparsamkeit nach dem Haushaltsrecht sind beachtet.",
    "Beihilferechtliche Fragen stellen sich nach Prüfung der Verwaltung nicht.",
    "Eine Genehmigung der Rechtsaufsicht ist nach derzeitiger Einschätzung nicht erforderlich.",
    "Private Rechte Dritter werden nach Einschätzung der Verwaltung nicht beeinträchtigt.",
    "Die Verwaltung hat die einschlägige Rechtsprechung ausgewertet.",
  ],
  beteiligung: [
    "Die Öffentlichkeit wurde über das Amtsblatt und die Internetseite der Stadt informiert.",
    "Rückmeldungen aus der Bürgerschaft wurden gesammelt, ausgewertet und, soweit möglich, berücksichtigt.",
    "Die Gleichstellungsbeauftragte wurde beteiligt und hat keine Bedenken geäußert.",
    "Hinweise aus dem Seniorenbeirat und dem Jugendforum wurden aufgenommen.",
    "Die Abstimmung mit den Nachbargemeinden hat keine Einwände ergeben.",
    "Die Ortsteilvertretungen wurden informiert und hatten Gelegenheit zur Stellungnahme.",
    "Die Feuerwehr wurde zu Fragen der Zufahrt und des Brandschutzes angehört.",
    "Die Personalvertretung wurde unterrichtet, soweit Belange der Beschäftigten berührt sind.",
    "Die Kommunikation gegenüber der Öffentlichkeit begleitet die Pressestelle.",
    "Der Behindertenbeauftragte hat die Unterlagen erhalten und Anregungen zur Barrierefreiheit gegeben.",
    "Die betroffenen Vereine und Verbände wurden angeschrieben.",
    "Eine Informationsveranstaltung für Interessierte ist vorgesehen.",
    "Die Fraktionen wurden in einer Besprechung der Fraktionsvorsitzenden unterrichtet.",
    "Die Kirchengemeinden und sozialen Träger wurden, soweit betroffen, einbezogen.",
  ],
  abwaegung: [
    "Alternativen, die geprüft und verworfen wurden, sind in der Anlage dargestellt.",
    "Gegen das Vorhaben sprechen vor allem die Belastungen während der Umsetzung, die jedoch zeitlich begrenzt sind.",
    "Für das Vorhaben spricht, dass es einen dauerhaften Nutzen für die Bürgerinnen und Bürger erwarten lässt.",
    "Die Verwaltung hat die Vor- und Nachteile sorgfältig gegeneinander abgewogen.",
    "Ein Verzicht auf das Vorhaben würde die bestehenden Probleme nicht lösen, sondern lediglich verschieben.",
    "Die Folgekosten für Betrieb und Unterhalt sind in der Abwägung berücksichtigt.",
    "Die Auswirkungen auf das Klima wurden geprüft und sind in der Anlage beschrieben.",
    "Eine Verschiebung des Vorhabens würde nach Einschätzung der Verwaltung zu höheren Kosten führen.",
    "Die Verwaltung sieht keine gleichwertige Alternative, die mit geringerem Aufwand dasselbe Ziel erreicht.",
    "Die Interessen der Betroffenen wurden mit dem öffentlichen Interesse abgewogen.",
    "Mit der vorgeschlagenen Lösung bleiben spätere Erweiterungen möglich.",
    "Die Erfahrungen aus früheren Vorhaben sind in die Abwägung eingeflossen.",
  ],
};

/** Deterministic PRNG (mulberry32), so the document is byte-stable. */
function prng(seed) {
  let a = seed >>> 0;
  return () => {
    a = (a + 0x6d2b79f5) >>> 0;
    let t = a;
    t = Math.imul(t ^ (t >>> 15), t | 1);
    t ^= t + Math.imul(t ^ (t >>> 7), t | 61);
    return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
  };
}

/**
 * Paragraphs of one section: the pool is shuffled once per item and split
 * into paragraphs of the given sizes, so no sentence repeats within an item.
 */
function section(pool, sizes, rand, fb) {
  const list = [...pool];
  for (let i = list.length - 1; i > 0; i -= 1) {
    const j = Math.floor(rand() * (i + 1));
    [list[i], list[j]] = [list[j], list[i]];
  }
  const sentences = list.map((sentence) => sentence.replaceAll("{fb}", fb));
  const out = [];
  let at = 0;
  for (const size of sizes) {
    out.push(sentences.slice(at, at + size));
    at += size;
  }
  return out;
}

const paragraph = (sentences) => sentences.join(" ");

function renderTop(top, nr) {
  const rand = prng(719_000 + nr);
  const fb = top.fachbereich;
  const fbCap = fb.charAt(0).toUpperCase() + fb.slice(1);
  const lines = [];
  lines.push(`## TOP ${nr}: ${top.titel}`, "");
  lines.push(`Vorlage 2026/V-${String(300 + nr)} · ${fbCap} · öffentlich`, "");
  lines.push("### Sachverhalt", "");
  const [s1, s2, s3] = section(POOL.sachverhalt, [5, 5, 5], rand, fb);
  lines.push(paragraph([top.kern, ...s1]), "", paragraph(s2), "");
  if (top.frist) lines.push(top.frist[1], "");
  lines.push(paragraph(s3), "");
  lines.push("### Rechtliche Würdigung", "");
  for (const p of section(POOL.recht, [5, 4], rand, fb)) lines.push(paragraph(p), "");
  lines.push("### Beteiligung", "");
  for (const p of section(POOL.beteiligung, [5, 4], rand, fb)) lines.push(paragraph(p), "");
  lines.push("### Abwägung", "");
  for (const p of section(POOL.abwaegung, [4, 4], rand, fb)) lines.push(paragraph(p), "");
  lines.push("### Finanzielle Auswirkungen", "");
  if (top.auszahlungen) {
    lines.push("| Haushaltsjahr | Haushaltsstelle | Auszahlungen |", "|---|---|---|");
    for (const [jahr, stelle, , text] of top.auszahlungen) lines.push(`| ${jahr} | ${stelle} | ${text} |`);
    lines.push("");
  } else {
    lines.push(top.keineFinanzen ?? "Keine.", "");
  }
  lines.push("### Vorberatung", "");
  lines.push(top.ausschuss ?? "Eine Vorberatung in einem Ausschuss hat nicht stattgefunden.", "");
  if (top.beschluss) {
    lines.push("### Beschlussvorschlag", "", top.beschluss, "");
  } else if (top.bekanntgabe) {
    lines.push("### Hinweis", "", "Zu diesem Tagesordnungspunkt ist kein Beschluss vorgesehen.", "");
  } else {
    lines.push("### Hinweis", "", `Zu diesem Tagesordnungspunkt ist kein Beschluss vorgesehen. ${top.kenntnis}`, "");
  }
  return lines.join("\n");
}

export const SITZUNGSMAPPE_NAME = "sitzungsmappe-2026-12-09.md";

export function sitzungsmappe() {
  const head = [
    "# Sitzungsmappe: Öffentliche Sitzung des Stadtrats der Stadt Musterstadt am 09.12.2026",
    "",
    "Beginn: 18:30 Uhr, Sitzungssaal des Rathauses.",
    "",
    "## Tagesordnung",
    "",
    ...TOPS.map((top, i) => `${i + 1}. ${top.titel}`),
    "",
    "---",
    "",
  ].join("\n");
  return head + TOPS.map((top, i) => renderTop(top, i + 1)).join("\n---\n\n");
}

/** Expected answers of task 10, derived from the agenda data. */
export function expectedAnswers() {
  const numbered = TOPS.map((top, i) => ({ ...top, nr: i + 1 }));
  const outflow2027 = (top) => (top.auszahlungen ?? []).filter(([jahr]) => jahr === 2027).reduce((s, [, , euro]) => s + euro, 0);
  return {
    tops_auszahlungen_2027_ueber_100000: numbered.filter((top) => outflow2027(top) > 100_000).map((top) => top.nr),
    summe_auszahlungen_2027: numbered.reduce((s, top) => s + outflow2027(top), 0),
    tops_frist_vor_2027_02_01: numbered.filter((top) => top.frist && top.frist[0] < "2027-02-01").map((top) => top.nr),
    tops_ohne_beschluss: numbered.filter((top) => top.beschluss === null).map((top) => top.nr),
    tops_ausschuss_abweichend: numbered.filter((top) => /abweichend/.test(top.ausschuss ?? "")).map((top) => top.nr),
  };
}
