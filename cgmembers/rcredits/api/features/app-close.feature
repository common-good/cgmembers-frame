Feature: App Close Account
AS a member using the CGPay store app
I WANT to ask, in the app, to close my account
SO I can leave without writing to Common Good (app stores require this)
# /cgpay/close (server-to-server) closes nothing: it tells the community administrator, who settles the balance and any approved payments, then closes the account.

Setup:
  Given members:
  | uid  | fullName | phone  | email | cc  | flags | pass | city | state | balance |*
  | .ZPA | Abe One  | +20001 | a@    | ccA | ok    | Aa1  | Aton | AL    | 0       |
  | .ZPB | Bea Two  | +20002 | b@    | ccB | ok    | Bb2  | Bton | MA    | 12.34   |
  And member ".ZPB" has a token from server "%STAGE" kept as var "tokB"

# Rule: Staff are told, with what must be settled first; the account stays open until they close it.

Scenario: A member asks to close the account
  Given these "tx_requests":
  | nvid | created   | status       | amount | payer | payee | for      |*
  |    1 | %today-5d | %TX_APPROVED |     10 | .ZPB  | .ZPA  | lunch    |
  When cgpay posts "close" with:
  | token |*
  | %tokB |
  Then we reply "got" with JSON:
  | ok   |*
  | true |
  And we tell ".ZPB" CO "Bea Two asks to close the account (NEWZPB)" with subs:
  | balance | unpaid |*
  | $12.34  | 1      |

Scenario: A signed-out app cannot ask
  When cgpay posts "close" with:
  | token |*
  | bad   |
  Then we reply "unauth" with JSON values:
  | error     |*1
  | bad-token |

# Rule: On demo nobody is told (store reviewers try it there; the daily purge removes demo accounts).

Scenario: A demo member asks to close the account
  Given this server is demo
  And member ".ZPB" has a token from server "demo" kept as var "tokB"
  When cgpay posts "close" with:
  | token |*
  | %tokB |
  Then we reply "got" with JSON:
  | ok   |*
  | true |
  And we tell no community admin about ".ZPB"
