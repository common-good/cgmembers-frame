Feature: Undo by transaction id
AS a member using the CGPay store app or the website
I WANT to undo a transaction of the last few minutes from my dashboard
SO a mistake is fixed at once when that is fair to the other party
# The store app and node's website call /cgpay/undo through node (server-to-server), the app with its sign-in token, the website with the member's session.
# Money that came to the member goes back at once. A payment the member made goes back at once within 15 minutes when the payee's balance
# (not counting any credit line) covers it; otherwise the payee is asked for a refund. A charge someone else made is disputed.

Setup:
  Given members:
  | uid  | fullName | phone  | email | cc  | flags    | pass | city | state | balance | floor |*
  | .ZPA | Abe One  | +20001 | a@    | ccA | ok,admin | Aa1  | Aton | AL    | 1000    | 0     |
  | .ZPB | Bea Two  | +20002 | b@    | ccB | ok       |      | Bton | MA    | 1000    | -500  |
  | .ZPC | Coco Co  | +20003 | c@    | ccC | ok,co    |      | Cton | CA    | 1000    | 0     |
  And these "u_relations":
  | main | agent | num | permission |*
  | .ZPC | .ZPA  |   1 | manage     |
  And member ".ZPA" has a token from server "%STAGE" kept as var "tokA"

# Rule: A payment made within 15 minutes is reversed at once when the payee's balance covers it.

Scenario: The app undoes a payment the payee's balance covers
  Given these "txs":
  | xid | actorId | uid1 | uid2 | amt | for2  | created  |*
  | 1   | .ZPA    | .ZPA | .ZPB | 100 | stuff | %now-10n |
  When cgpay posts "undo" with:
  | token | actorId | xid |*
  | %tokA | K6VMDCA | 1   |
  Then we reply "ok" with JSON values:
  | ok   | outcome  | xid |*1
  | 1    | reversed | 2   |
  And these "txs":
  | xid | actorId | uid1 | uid2 | amt  | reversesXid |*
  | 2   | .ZPA    | .ZPA | .ZPB | -100 | 1           |
  And count "tx_requests" is 0

Scenario: The app undoes a payment the payee's balance does not cover
  Given these "txs":
  | xid | actorId | uid1 | uid2 | amt | for2  | created  |*
  | 1   | .ZPA    | .ZPA | .ZPB | 100 | stuff | %now-10n |
  And members have:
  | uid  | balance |*
  | .ZPB | 99      |
  When cgpay posts "undo" with:
  | token | actorId | xid |*
  | %tokA | K6VMDCA | 1   |
  Then we reply "ok" with JSON values:
  | ok   | outcome   |*1
  | 1    | requested |
  And count "txs" is 1
  And these "tx_requests":
  | payer | payee | amount | purpose | reversesXid | status     |*
  | .ZPB  | .ZPA  | 100    | stuff   | 1           | %TX_PENDING |

Scenario: The app undoes a payment made more than 15 minutes ago
  Given these "txs":
  | xid | actorId | uid1 | uid2 | amt | for2  | created  |*
  | 1   | .ZPA    | .ZPA | .ZPB | 100 | stuff | %now-16n |
  When cgpay posts "undo" with:
  | token | actorId | xid |*
  | %tokA | K6VMDCA | 1   |
  Then we reply "ok" with JSON values:
  | ok   | outcome   |*1
  | 1    | requested |
  And count "txs" is 1

# Rule: Money that came to the member goes back at once, however long ago, and a charge someone else made is disputed.

Scenario: The app gives back a payment received long ago
  Given these "txs":
  | xid | actorId | uid1 | uid2 | amt | for2  | created |*
  | 1   | .ZPB    | .ZPB | .ZPA | 100 | stuff | %now-2d |
  When cgpay posts "undo" with:
  | token | actorId | xid |*
  | %tokA | K6VMDCA | 1   |
  Then we reply "ok" with JSON values:
  | ok   | outcome  | xid |*1
  | 1    | reversed | 2   |

Scenario: The app undoes a charge a company made on the member
  Given these "txs":
  | xid | actorId | uid1 | uid2 | amt | for2  | created  |*
  | 1   | .ZPC    | .ZPB | .ZPC | 100 | stuff | %now-10n |
  And member ".ZPB" has a token from server "%STAGE" kept as var "tokB"
  When cgpay posts "undo" with:
  | token | actorId | xid |*
  | %tokB | K6VMDCB | 1   |
  Then we reply "ok" with JSON values:
  | ok   | outcome  |*1
  | 1    | disputed |
  And count "txs" is 1

# Rule: The website undoes with the member's session; a bank transfer, someone else's transaction and a second undo are refused.

Scenario: The website undoes a payment for a company the member manages
  Given these "txs":
  | xid | actorId | uid1 | uid2 | agt1 | amt | for2  | created  |*
  | 1   | .ZPC    | .ZPC | .ZPB | .ZPA | 100 | stuff | %now-10n |
  And member ".ZPA" has a live-site session for ".ZPC" kept as var "sessA"
  When cgpay posts "undo" with:
  | ssid   | xid |*
  | %sessA | 1   |
  Then we reply "ok" with JSON values:
  | ok   | outcome  | xid |*1
  | 1    | reversed | 2   |
  And these "txs":
  | xid | actorId | uid1 | uid2 | amt  | reversesXid |*
  | 2   | .ZPC    | .ZPC | .ZPB | -100 | 1           |

Scenario: The website undoes with no session
  When cgpay posts "undo" with:
  | ssid  | xid |*
  | sess9 | 1   |
  Then we reply "unauth" with JSON values:
  | error       |*1
  | bad-session |

Scenario: The app undoes a bank transfer
  Given these "txs2":
  | txid | payee | amount | created  | completed | deposit |*
  | 11   | .ZPA  | 100    | %now-10n | 0         | 0       |
  When cgpay posts "undo" with:
  | token | actorId | xid |*
  | %tokA | K6VMDCA | 1   |
  Then we reply "notfound" with JSON values:
  | error |*1
  | bank  |

Scenario: The app undoes someone else's transaction
  Given these "txs":
  | xid | actorId | uid1 | uid2 | amt | for2  | created  |*
  | 1   | .ZPB    | .ZPB | .ZPC | 100 | stuff | %now-10n |
  When cgpay posts "undo" with:
  | token | actorId | xid |*
  | %tokA | K6VMDCA | 1   |
  Then we reply "notfound" with JSON values:
  | error |*1
  | no-tx |

Scenario: The app undoes a transaction twice
  Given these "txs":
  | xid | actorId | uid1 | uid2 | amt | for2  | created  |*
  | 1   | .ZPA    | .ZPA | .ZPB | 100 | stuff | %now-10n |
  When cgpay posts "undo" with:
  | token | actorId | xid |*
  | %tokA | K6VMDCA | 1   |
  And cgpay posts "undo" with:
  | token | actorId | xid |*
  | %tokA | K6VMDCA | 1   |
  Then we reply "ok" with JSON values:
  | ok |*1
  | 0  |
  And count "txs" is 2
