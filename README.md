# n8n – příjem objednávek přes webhook do Postgresu

Cvičný projekt na modelovém scénáři: firma, která dělá pracovnělékařské prohlídky, chce dostávat objednávky od klientů přes webový formulář nebo z jiného systému, ne e-mailem. Objednávka se ověří, uloží do databáze a každé ráno přijde souhrn za předchozí den.

Běží na mém self-hosted n8n: [n8n-server](https://github.com/daniel-becher/n8n-server).

## Jak to funguje

```mermaid
flowchart LR
    K[Formulář / systém klienta] -- POST JSON --> W[Webhook]
    W --> V[Kontrola objednávky<br/>Code node]
    V -- nekompletní --> R1[Odpověď: seznam chyb]
    V -- kompletní --> D[Ověření duplicity<br/>SQL EXISTS]
    D --> I[(Postgres<br/>tabulka objednavky)]
    I -- OK --> R2[Odpověď: odesláno]
    D -- chyba DB --> T[Telegram:<br/>celá objednávka]
    I -- chyba DB --> T
    T -- odesláno --> R3[Odpověď: přijato]
    T -- chyba --> R4[Odpověď: chyba serveru]
```

### Workflow

| Soubor | Co dělá |
| --- | --- |
| `workflows/objednavky_prijem.json` | Webhook (POST) → validace v Code nodu → kontrola duplicity → zápis do Postgresu → odpověď klientovi přes *Respond to Webhook*. Když databáze nefunguje, objednávka se nezahodí, ale odejde celá do Telegramu. |
| `workflows/objednavky_vcerejsi_souhrn.json` | Každý den v 8:00: SQL spočítá včerejší objednávky podle typu prohlídky (časové pásmo Europe/Prague) → Code node sestaví text → Gmail. Chyby databáze i Gmailu hlásí Telegram. |
| `workflows/objednavky_zobrazeni_sql.json` | Pomocný ruční dotaz na obsah tabulky. |
| `schema.sql` | Definice tabulky. |

## Rozhodnutí a proč

- **Validace v Code nodu + IF**, `NOT NULL` v databázi je jen pojistka. Klient dostane srozumitelný seznam toho, co chybí, ne chybu z databáze.
- **Respond to Webhook místo automatické odpovědi**: klient dostane odpověď podle toho, jak zpracování skutečně dopadlo.
- **Výpadek databáze neznamená ztracenou objednávku**: objednávka odejde do Telegramu a klient dostane „Přijato“ až po úspěšném odeslání. Když selže i Telegram, klient se dozví, že má zkusit později.
- **Duplicity se neodmítají**: stejná osoba + firma + typ prohlídky za posledních 24 hodin se zapíše s příznakem `mozna_duplicita`. Nic se neztratí a o duplicitě rozhodne člověk. Klient dostane stejnou odpověď jako u nové objednávky, aby odpověď neprozrazovala, kdo už v systému je (GDPR).
- **Query Parameters (`$1, $2, $3`)** v SQL místo skládání textu: ochrana proti SQL injection.
- **Ruční mapování sloupců** při zápisu: do tabulky jde jen to, co má, ne všechno, co klient pošle.
- **Souhrn počítá SQL** (`COUNT` + `GROUP BY`, `date_trunc` v časovém pásmu Europe/Prague), Code node jen skládá text.
- **Chyby u konkrétních nodů** (error output) místo jednoho globálního Error workflow: u každé chyby je jasné, co se má stát dál.

## Ukázkový požadavek

```bash
curl -X POST https://<tvoje-n8n>/webhook/objednavky \
  -H "Content-Type: application/json" \
  -d '{
    "firma": "Ukázková s.r.o.",
    "kontaktni_email": "personalni@example.com",
    "jmeno": "Jan Novák",
    "pozice": "skladník",
    "typ_prohlidky": "vstupni",
    "preferovany_termin": "příští týden dopoledne",
    "poznamka": "práce ve výškách"
  }'
```

Povinné: `firma`, `kontaktni_email`, `jmeno`, `typ_prohlidky` (`vstupni`, `periodicka`, `vystupni`, `mimoradna`).

| Situace | Odpověď |
| --- | --- |
| uloženo | `Formulář úspěšně odeslán.` |
| chybí údaje / špatný typ | seznam chyb, např. `["Chybí jméno!"]` |
| databáze nedostupná, objednávka odešla do Telegramu | `Přijato. Potvrdíme později.` |
| nefunguje ani Telegram | `Chyba server. Zkuste to prosím později.` |

## Jak to rozběhnout

1. V Postgresu vytvořit databázi `objednavky` a spustit `schema.sql`.
2. V n8n vytvořit credentials: Postgres, Telegram, Gmail (OAuth2).
3. Importovat JSONy ze složky `workflows/` (*Import from File*) a v nodech vybrat svoje credentials.
4. Nahradit zástupné hodnoty: `TVUJ_TELEGRAM_CHAT_ID` v Telegram nodech a `prijemce@example.com` v Code nodu „Připrav email“.
5. Workflow zapnout (Publish).

Ve veřejných exportech jsou místo skutečných hodnot zástupné: cesta webhooku, Telegram chat ID a e-mail příjemce. Hesla ani tokeny export z n8n neobsahuje.
