Feature: CGPay gift
AS the node cgpay app
I WANT PHP to make the payment of a member's gift to Common Good, after I have written any new recurring gift
SO the payment, the invoice for an account not active yet, and the notices all come from PHP's transaction engine.

Setup:
  Given members:
  | uid  | fullName | address | city  | state | zip   | postalAddr | flags           |*
  | .ZZA | Abe One  | 1 A St. | Atown | AK    | 01000 | 1 A, A, AK | ok,confirmed    |
  | .ZZB | Bea Two  | 2 B St. | Btown | UT    | 02000 | 2 B, B, UT |                 |
  | .ZZC | Cor Pub  | 3 C St. | Ctown | CT    | 03000 | 3 C, C, CT | ok,confirmed,co |
  And balances:
  | uid  | balance |*
  | cgf  |       0 |
  | .ZZA |     100 |
  | .ZZC |     100 |

# Rule: An active account pays at once, and PHP thanks the member

Scenario: The node app asks for a one-time gift
  When cgpay posts "gift" with:
  | uid  | amount | period | recursId | honor  | honored |*
  | .ZZA | 10     | once   |          | memory | Jane Do |
  Then we reply "ok" with JSON values:
  | ok | message |*1
  | 1  | ?       |
  And these "txs":
  | xid | created | amount | payer | payee | purpose  |*
  |   1 | %today  |     10 | .ZZA  | cgf   | donation |
  And we say "status": "gift thanks|cggift thanks" with subs:
  | coName | %PROJECT |**
  And we message "gift sent" to member ".ZZA" with subs:
  | amount | $10 |**
  And we message "paid you linked" to member "cgf" with subs:
  | otherName | amount | payeePurpose | aPayLink |*
  | Abe One   | $10    | donation     | ?        |

Scenario: The node app asks for the first payment of a new recurring gift
  Given these "tx_timed":
  | id | start  | from | to  | amount | period | purpose  | flags |*
  |  1 | %today | .ZZA | cgf |     10 | month  | donation | gift  |
  When cgpay posts "gift" with:
  | uid  | amount | period | recursId | honor | honored |*
  | .ZZA | 10     | month  | 1        |       |         |
  Then we reply "ok" with JSON values:
  | ok | message |*1
  | 1  | ?       |
  And these "txs":
  | xid | created | amount | payer | payee    | purpose  | recursId | flags    |*
  |   1 | %today  |     10 | .ZZA  | regulars | donation |        1 | gift,thx |

Scenario: A company's new recurring gift
  Given these "tx_timed":
  | id | start  | from | to  | amount | period | purpose  | flags |*
  |  1 | %today | .ZZC | cgf |     10 | month  | donation | gift  |
  When cgpay posts "gift" with:
  | uid  | amount | period | recursId | honor | honored |*
  | .ZZC | 10     | month  | 1        |       |         |
  Then these "txs":
  | xid | created | amount | payer | payee    | purpose  |*
  |   1 | %today  |     10 | .ZZC  | regulars | donation |
  And we say "status": "gift thanks|cggift thanks" with subs:
  | coName | %PROJECT |**

# Rule: A new recurring gift replaces the earlier one, whose unpaid invoices go too

Scenario: The node app asks for a recurring gift that replaces an earlier one
  Given these "tx_timed":
  | id | start     | from | to  | amount | period | purpose  | flags |*
  | 1  | %today-1d | .ZZA | cgf |     25 | year   | donation | gift  |
  | 2  | %today    | .ZZA | cgf |     10 | month  | donation | gift  |
  When cgpay posts "gift" with:
  | uid  | amount | period | recursId | honor | honored |*
  | .ZZA | 10     | month  | 2        |       |         |
  Then we say "status": "prev gift canned"
  And these "txs":
  | xid | created | amount | payer | payee    | purpose  | recursId |*
  |   1 | %today  |     10 | .ZZA  | regulars | donation | 2        |
  And these "tx_timed":
  | id | start     | from | to  | amount | period | end  |*
  | 1  | %today-1d | .ZZA | cgf |     25 | year   | %now |
  | 2  | %today    | .ZZA | cgf |     10 | month  | %NUL |

Scenario: The node app asks for a recurring gift of zero, which ends the earlier one
  Given these "tx_timed":
  | id | start     | from | to  | amount | period | purpose  | flags |*
  | 1  | %today-1d | .ZZA | cgf |     25 | year   | donation | gift  |
  When cgpay posts "gift" with:
  | uid  | amount | period | recursId | honor | honored |*
  | .ZZA | 0      | year   |          |       |         |
  Then we reply "ok" with JSON values:
  | ok | message                                          |*1
  | 1  | Your previous recurring gift has been canceled. |
  And count "txs" is 0
  And these "tx_timed":
  | id | start     | from | to  | amount | period | end  |*
  | 1  | %today-1d | .ZZA | cgf |     25 | year   | %now |

# Rule: Without the funds, or before the account is active, the gift is an approved invoice, paid later

Scenario: The node app asks for a gift the member cannot pay yet
  When cgpay posts "gift" with:
  | uid  | amount | period | recursId | honor | honored |*
  | .ZZA | 200    | once   |          |       |         |
  Then we say "status": "gift transfer later"
  And these "tx_requests":
  | nvid | created | amount | payer | payee | purpose  | flags        | status   |*
  |    1 | %today  |    200 | .ZZA  | cgf   | donation | gift,funding | approved |

Scenario: The node app asks for the first payment of a new member's recurring gift
  Given these "tx_timed":
  | id | start  | from | to  | amount | period | purpose  | flags |*
  |  1 | %today | .ZZB | cgf |     50 | year   | donation | gift  |
  When cgpay posts "gift" with:
  | uid  | amount | period | recursId | honor | honored |*
  | .ZZB | 50     | year   | 1        |       |         |
  Then we reply "ok" with JSON values:
  | ok | message                                                       |*1
  | 1  | Funds will be transferred when you have money in your account. |
  And these "tx_requests":
  | nvid | created | amount | payer | payee | purpose  | status   | recursId |*
  |    1 | %today  |     50 | .ZZB  | cgf   | donation | approved | 1        |
  And count "txs" is 0

# Rule: Only the member's own running recurring gift can be named

Scenario: The node app names someone else's recurring gift
  Given these "tx_timed":
  | id | start  | from | to  | amount | period | purpose  | flags |*
  |  1 | %today | .ZZC | cgf |     10 | month  | donation | gift  |
  When cgpay posts "gift" with:
  | uid  | amount | period | recursId | honor | honored |*
  | .ZZA | 10     | month  | 1        |       |         |
  Then we reply "syntax" with: "?"

# Rule: The monthly donation for printed statements is separate from the member's other gifts

Scenario: The node app starts a donation for printed statements
  Given these "tx_timed":
  | id | start     | from | to  | amount | period | purpose  | flags |*
  | 1  | %today-1d | .ZZA | cgf |     25 | year   | donation | gift  |
  When cgpay posts "statement-gift" with:
  | uid  | on |*
  | .ZZA | 1  |
  Then we reply "ok" with JSON values:
  | ok | message |*1
  | 1  | ?       |
  And these "tx_timed":
  | id | start     | from | to  | amount            | period | purpose         | flags | end  |*
  | 1  | %today-1d | .ZZA | cgf |                25 | year   | donation        | gift  | %NUL |
  | 2  | %now      | .ZZA | cgf | %R_STATEMENT_COST | month  | %STATEMENT_GIFT | gift  | %NUL |
  And these "txs":
  | xid | created | amount            | payer | payee    | purpose         | recursId |*
  |   1 | %today  | %R_STATEMENT_COST | .ZZA  | regulars | %STATEMENT_GIFT | 2        |

  When cgpay posts "statement-gift" with:
  | uid  | on |*
  | .ZZA | 1  |
  Then we reply "ok" with JSON values:
  | ok | message |*1
  | 1  |         |
  And count "tx_timed" is 2
  And count "txs" is 1

Scenario: The node app starts a donation for printed statements for an account not active yet
  When cgpay posts "statement-gift" with:
  | uid  | on |*
  | .ZZB | 1  |
  Then we reply "ok" with JSON values:
  | ok | message |*1
  | 1  | ?       |
  And these "tx_requests":
  | nvid | amount            | payer | payee | purpose         | status       | recursId |*
  |    1 | %R_STATEMENT_COST | .ZZB  | cgf   | %STATEMENT_GIFT | %TX_APPROVED | 1        |
  And count "txs" is 0

  When cgpay posts "statement-gift" with:
  | uid  | on |*
  | .ZZB | 0  |
  Then we say "status": "statement gift ended"
  And count "tx_requests" is 0
  And these "tx_timed":
  | id | from | purpose         | end  |*
  | 1  | .ZZB | %STATEMENT_GIFT | %now |

Scenario: A new recurring gift does not replace the donation for printed statements
  Given these "tx_timed":
  | id | start     | from | to  | amount | period | purpose         | flags |*
  | 1  | %today-1d | .ZZA | cgf |     10 | month  | %STATEMENT_GIFT | gift  |
  | 2  | %today    | .ZZA | cgf |     50 | year   | donation        | gift  |
  When cgpay posts "gift" with:
  | uid  | amount | period | recursId | honor | honored |*
  | .ZZA | 50     | year   | 2        |       |         |
  Then these "tx_timed":
  | id | amount | end  |*
  | 1  |     10 | %NUL |
  | 2  |     50 | %NUL |

Scenario: The node app asks for a donation for an unknown account
  When cgpay posts "statement-gift" with:
  | uid | on |*
  | 0   | 1  |
  Then we reply "syntax"
