Feature: Community Bits
AS a Common Good community administrator
I WANT to know when I should ask local members to get their balance up to zero
SO our Common Good community doesn't go bankrupt.

Setup:
  Given members:
  | uid  | fullName   | address | city  | state | zip   | country | postalAddr | flags        | created   |*
  | .ZZA | Abe One    | 1 A St. | Atown | AL    | 01000 | US      | 1 A, A, AK | ok,confirmed | %daystart-5m |
  | .ZZB | Bea Two    | 2 B St. | Btown | AL    | 01000 | US      | 2 B, B, AK | ok,confirmed | %daystart-5m |
  And balances:
  | uid  | balance | floor |*
  | cgf  |       0 |     0 |
  | .ZZA |     100 |   -20 |

Scenario: Community bans spending below zero
  Given a community "-2" with members ".ZZA .ZZB"
  And these "r_stats":
  | created       | ctty | usdIn | usdOut |*
  | %daystart-90d |   -2 |   200 |    -80 |
  | %daystart-60d |   -2 |   201 |    -90 |
  | %daystart-30d |   -2 |   202 |   -100 |
  | %daystart     |   -2 |   203 |   -110 |
  When cron runs "cttyStats"
  Then we tell "-2" CO "credit ban on" with subs:
  | months |*
  |      3 |

Scenario: a statistic is suddenly wrong
  Given these "r_stats":
  | ctty | created      | pAccts | balsPos |*
  |    0 | %daystart-1d |      2 |  900.00 |
  When cron runs "cttyStats"
  Then we tell tech "statistics look wrong" with subs: ""
  And the alert "statistics look wrong" says "pAccts: 2 to 0; balsPos: 900 to 0"

Scenario: the bank transfer table and the ledger drift apart
  Given these "txs2":
  | txid | payee | amount | created   | completed |*
  |  100 | .ZZA  |   1000 | %today-9d | %today-8d |
  When cron runs "cttyStats"
  Then we do not tell admin "bank transfers drifted from the ledger"
  Given bank transfer "100" amount changes to "950"
  When cron runs "cttyStats"
  Then we tell tech "bank transfers drifted from the ledger" with subs: ""
  And the alert "bank transfers drifted from the ledger" says "-50"
