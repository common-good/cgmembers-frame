Feature: Close my account
AS a member using the CGPay store app or the website
I WANT to close my account myself
SO I can leave without writing to Common Good (the app stores require this)
# /cgpay/close (server-to-server) follows Acct::close(), as the Unsubscribe page does: an account with no transactions is deleted;
# any other is closed (no payments, no app sign-in), its records kept. A positive balance goes to the bank (or, with no bank, to Common Good
# if the member chooses); a negative one is drawn from the bank, and the account closes when the draw arrives.

Setup:
  Given members:
  | uid  | fullName | phone  | email | cc  | flags        | pass | city | state | balance | floor | bankAccount |*
  | .ZPA | Abe One  | +20001 | a@    | ccA | ok,bankOk    | Aa1  | Aton | AL    | 0       | 0     | USkk9000001 |
  | .ZPB | Bea Two  | +20002 | b@    | ccB | ok,bankOk    | Bb2  | Bton | MA    | 12.34   | 0     | USkk9000002 |
  | .ZPC | Citre    | +20003 | c@    | ccC | ok,co        |      | Cton | MA    | 0       | 0     |             |
  | .ZPD | Dee Four | +20004 | d@    | ccD | ok           | Dd4  | Dton | MA    | 20      | 0     |             |
  | .ZPE | Eli Five | +20005 | e@    | ccE | ok,bankOk    | Ee5  | Eton | MA    | -30     | 0     | USkk9000005 |
  And these "u_relations":
  | main | agent | num | permission |*
  | .ZPC | .ZPA  |   1 | manage     |
  | .ZPC | .ZPD  |   2 | sell       |
  | .ZPC | .ZPB  |   3 | manage     |
  And member ".ZPA" has a token from server "%STAGE" kept as var "tokA"
  And member ".ZPB" has a token from server "%STAGE" kept as var "tokB"
  And member ".ZPD" has a token from server "%STAGE" kept as var "tokD"
  And member ".ZPE" has a token from server "%STAGE" kept as var "tokE"

# Rule: The app and the page first ask what closing would do, without a password, and say it plainly.

Scenario: The app asks what closing would do to an account with a positive balance and a bank
  When cgpay posts "close" with:
  | token | actorId | check |*
  | %tokB | K6VMDCB | 1     |
  Then we reply "ok" with JSON values:
  | outcome | name    | balance | last4 | unpaid |*1
  | refund  | Bea Two | 12.34   | 0002  | 0      |
  And member ".ZPB" is not closed

Scenario: The app asks what closing would do to an activated account, whose bank account number is stored encrypted
  Given members have:
  | uid  | activated | bankAccount | last4bank |*
  | .ZPB | %today-9d | USkk9000006 | 0006      |
  When cgpay posts "close" with:
  | token | actorId | check |*
  | %tokB | K6VMDCB | 1     |
  Then we reply "ok" with JSON values:
  | outcome | name    | balance | last4 | unpaid |*1
  | refund  | Bea Two | 12.34   | 0006  | 0      |
  And member ".ZPB" is not closed

# Rule: Closing takes the member's password.

Scenario: A member gives the wrong password
  When cgpay posts "close" with:
  | token | actorId | password |*
  | %tokB | K6VMDCB | wrong    |
  Then we reply "unauth" with JSON values:
  | error        |*1
  | bad-password |
  And member ".ZPB" is not closed

# Rule: An account with no transactions is deleted.

Scenario: A member with no transactions closes the account
  When cgpay posts "close" with:
  | token | actorId | password |*
  | %tokA | K6VMDCA | Aa1      |
  Then we reply "ok" with JSON values:
  | outcome |*1
  | deleted |
  And member ".ZPA" is gone
  And we email "acct-deleted" to member "a@" with subs:
  | qid    | fullName |*
  | NEWZPA | Abe One  |

Scenario: The deleted account's last copy is erased 30 days later
  When cgpay posts "close" with:
  | token | actorId | password |*
  | %tokA | K6VMDCA | Aa1      |
  Then count "x_users" is 1
  When cron runs "purgeZapped"
  Then count "x_users" is 1
  Given the time now is "%now+31d"
  When cron runs "purgeZapped"
  Then count "x_users" is 0

# Rule: A positive balance goes to the member's bank at once, and the account closes at once.

Scenario: A member with a positive balance and a bank closes the account
  When cgpay posts "close" with:
  | token | actorId | password |*
  | %tokB | K6VMDCB | Bb2      |
  Then we reply "ok" with JSON values:
  | outcome |*1
  | closed  |
  And these "txs2":
  | payee | amount |*
  | .ZPB  | -12.34 |
  And balances:
  | uid  | balance |*
  | .ZPB |       0 |
  And member ".ZPB" is closed
  And the token in var "tokB" no longer works
  And we email "acct-closed" to member ".ZPB" with subs:
  | qid    | fullName | site | done                                                      |*
  | NEWZPB | Bea Two  | ?    | Its balance of $12.34 is on its way to your bank account. |
  And we tell ".ZPB" CO "Bea Two asks to close the account (NEWZPB)" with subs:
  | outcome | balance |*
  | refund  | 12.34   |

# Rule: With no bank, the member chooses: connect one, or give the balance to Common Good.

Scenario: A member with a positive balance and no bank asks to close without choosing
  When cgpay posts "close" with:
  | token | actorId | password |*
  | %tokD | K6VMDCD | Dd4      |
  Then we reply "ok" with JSON values:
  | outcome | balance |*1
  | nobank  | 20      |
  And member ".ZPD" is not closed

Scenario: A member with a positive balance and no bank gives the balance to Common Good
  When cgpay posts "close" with:
  | token | actorId | password | choice |*
  | %tokD | K6VMDCD | Dd4      | donate |
  Then we reply "ok" with JSON values:
  | outcome |*1
  | closed  |
  And balances:
  | uid  | balance |*
  | .ZPD |       0 |
  And member ".ZPD" is closed

# Rule: A negative balance is drawn from the bank once the member confirms it, and the account closes when the draw arrives.

Scenario: A member with a negative balance is asked to confirm the bank
  When cgpay posts "close" with:
  | token | actorId | password |*
  | %tokE | K6VMDCE | Ee5      |
  Then we reply "ok" with JSON values:
  | outcome | balance | last4 |*1
  | draw    | -30     | 0005  |
  And count "txs2" is 0

Scenario: A member with a negative balance confirms the bank and the draw arrives
  When cgpay posts "close" with:
  | token | actorId | password | choice |*
  | %tokE | K6VMDCE | Ee5      | draw   |
  Then we reply "ok" with JSON values:
  | outcome |*1
  | drawing |
  And these "txs2":
  | payee | amount | completed |*
  | .ZPE  | 30     | 0         |
  And member ".ZPE" is not closed

  When cgpay posts "close" with:
  | token | actorId | check |*
  | %tokE | K6VMDCE | 1     |
  Then we reply "ok" with JSON values:
  | outcome |*1
  | waiting |

  Given the time now is "%now+6d"
  When cron runs "completeUsdTxs"
  Then balances:
  | uid  | balance |*
  | .ZPE |       0 |
  And member ".ZPE" is closed

Scenario: A member with a negative balance and no bank must connect one first
  Given members have:
  | uid  | bankAccount |*
  | .ZPE |             |
  When cgpay posts "close" with:
  | token | actorId | password | choice |*
  | %tokE | K6VMDCE | Ee5      | draw   |
  Then we reply "ok" with JSON values:
  | outcome   |*1
  | nobankneg |
  And member ".ZPE" is not closed

# Rule: Approved payment requests not yet paid must be paid or canceled first.

Scenario: A member with an unpaid approved request asks to close
  Given these "tx_requests":
  | nvid | created   | status       | amount | payer | payee | for   |*
  |    1 | %today-5d | %TX_APPROVED |     10 | .ZPB  | .ZPD  | lunch |
  When cgpay posts "close" with:
  | token | actorId | password |*
  | %tokB | K6VMDCB | Bb2      |
  Then we reply "ok" with JSON values:
  | outcome | unpaid |*1
  | unpaid  | 1      |
  And member ".ZPB" is not closed

# Rule: A manager may close a company they manage, by the same rules; other agents may not.

Scenario: The only manager of an open company asks to close their own account
  Given members:
  | uid  | fullName | email | flags | city | state |*
  | .ZPF | Fixit    | f@    | ok,co | Fton | MA    |
  And these "u_relations":
  | main | agent | num | permission |*
  | .ZPF | .ZPE  |   4 | manage     |
  When cgpay posts "close" with:
  | token | actorId | password | choice |*
  | %tokE | K6VMDCE | Ee5      | draw   |
  Then we reply "ok" with JSON values:
  | outcome     | companies |*1
  | onlymanager | Fixit     |
  And member ".ZPE" is not closed
  And we tell ".ZPE" CO "Eli Five asks to close the account (NEWZPE)" with subs:
  | outcome     | companies |*
  | onlymanager | Fixit     |

Scenario: A manager closes a company
  When cgpay posts "close" with:
  | token | actorId | password |*
  | %tokA | L6VMDCC0 | Aa1      |
  Then we reply "ok" with JSON values:
  | outcome | name  | co |*1
  | deleted | Citre | 1  |
  And member ".ZPC" is gone
  And member ".ZPA" is not closed

Scenario: A member signed in on the website closes the account
  Given member ".ZPB" has a live-site session for ".ZPB" kept as var "sessB"
  When cgpay posts "close" with:
  | ssid   | password |*
  | %sessB | Bb2      |
  Then we reply "ok" with JSON values:
  | outcome |*1
  | closed  |
  And member ".ZPB" is closed

Scenario: An agent who is not a manager tries to close a company on the website
  Given member ".ZPD" has a live-site session for ".ZPC" kept as var "sessD"
  When cgpay posts "close" with:
  | ssid   | password |*
  | %sessD | Dd4      |
  Then we reply "forbidden" with JSON values:
  | error       |*1
  | not-manager |
  And member ".ZPC" is not closed

Scenario: An agent who is not a manager tries to close a company
  When cgpay posts "close" with:
  | token | actorId | password |*
  | %tokD | L6VMDCC0 | Dd4      |
  Then we reply "forbidden" with JSON values:
  | error     |*1
  | bad-actor |

# Rule: Signed out, the page emails the account a link; the link closes it without a password.

Scenario: Someone asks for a close link by email
  When cgpay posts "close-link" with:
  | identifier |*
  | b@         |
  Then we reply "ok" with JSON values:
  | ok |*1
  | 1  |
  And we email "close-link" to member ".ZPB" with subs:
  | qid    | fullName | link |*
  | NEWZPB | Bea Two  | ?    |

  When cgpay posts "close" with:
  | code       | check |*
  | TESTDOCODE | 1     |
  Then we reply "ok" with JSON values:
  | outcome | name    |*1
  | refund  | Bea Two |

Scenario: Someone asks for a close link for no account
  When cgpay posts "close-link" with:
  | identifier   |*
  | NEWZZZ       |
  Then we reply "ok" with JSON values:
  | ok |*1
  | 1  |
  And we email "close-link" to no one

Scenario: Someone tries a bad close link
  When cgpay posts "close" with:
  | code | check |*
  | junk | 1     |
  Then we reply "unauth" with JSON values:
  | error    |*1
  | bad-code |

Scenario: A signed-out app cannot close
  When cgpay posts "close" with:
  | token | password |*
  | bad   | Bb2      |
  Then we reply "unauth" with JSON values:
  | error     |*1
  | bad-token |

# Rule: On demo the account closes too, but nobody is told (store reviewers try it there; the daily purge removes demo accounts).

Scenario: A demo member closes the account
  Given this server is demo
  And member ".ZPB" has a token from server "demo" kept as var "tokB"
  When cgpay posts "close" with:
  | token | actorId | password |*
  | %tokB | K6VMDCB | Bb2      |
  Then we reply "ok" with JSON values:
  | outcome |*1
  | closed  |
  And we tell no community admin about ".ZPB"
