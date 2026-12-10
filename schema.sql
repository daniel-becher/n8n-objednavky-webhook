-- Tabulka objednávek pracovnělékařských prohlídek (databáze "objednavky")
CREATE TABLE objednavky (
    id                 SERIAL PRIMARY KEY,
    datum              TIMESTAMPTZ NOT NULL DEFAULT now(),
    firma              TEXT NOT NULL,
    kontaktni_email    TEXT NOT NULL,
    jmeno              TEXT NOT NULL,
    pozice             TEXT,
    typ_prohlidky      TEXT NOT NULL,          -- vstupni | periodicka | vystupni | mimoradna
    preferovany_termin TEXT,
    poznamka           TEXT,
    mozna_duplicita    BOOLEAN DEFAULT false   -- stejná osoba + firma + typ za posledních 24 h
);
