Feature: Pay and charge from node's form
AS a member using node's website
I WANT to pay or charge another member by typing who, the amount and what for
SO I need not go to the member site's Pay and Charge page
# node's form calls PHP through node (server-to-server) with the member's live-site session: /cgpay/tx-form for what the form offers,
# /cgpay/who to find the other account as PHP's form does, and /cgpay/pay to check and make the payment or charge as PHP's form makes it.

Setup:
  Given members:
  | uid  | fullName | phone  | email | cc  | flags        | city | state | balance | floor |*
  | .ZPA | Abe One  | +20001 | a@    | ccA | ok,confirmed | Aton | AL    | 100     | 0     |
  | .ZPB | Bea Two  | +20002 | b@    | ccB | ok,confirmed | Bton | MA    | 100     | 0     |
  | .ZPC | Coco Co  | +20003 | c@    | ccC | ok,confirmed,co | Cton | CA    | 100     | 0     |
  | .ZPD | Dee Four | +20004 | d@    | ccD |              | Dton | DE    | 0       | 0     |
  | .ZPE | Bea Five | +20005 | e@    | ccE | ok,confirmed | Eton | ME    | 100     | 0     |
  | .ZPF | Our Pub  | +20006 | f@    | ccF | ok,confirmed,co | Fton | FL | 100     | 0     |
  | .ZPG | Gus Admin | +20007 | g@   | ccG | ok,confirmed,admin | Gton | GA | 100  | 0     |
  And selling:
  | uid  | selling      |*
  | .ZPC | lunch,dinner |
  And these "u_relations":
  | main | agent | num | permission |*
  | .ZPC | .ZPA  |   1 | manage     |
  | .ZPC | .ZPB  |   2 | read       |
  | .ZPF | .ZPB  |   1 | manage     |
  And these "u_company":
  | uid  | coFlags   |*
  | .ZPF | sponsored |
  And member ".ZPA" has a live-site session for ".ZPA" kept as var "sessA"

# Rule: The form is offered as the menu's Pay and Charge are, with the account's list of descriptions.

Scenario: The website asks what the form offers a member
  When cgpay posts "tx-form" with:
  | ssid   |*
  | %sessA |
  Then we reply "ok" with JSON values:
  | mayPay | mayCharge | hasCats | sponsored | nonmemberOk |*1
  | 1      | 1         | 0       | 0         | 0           |

Scenario: The website asks what the form offers a company's manager
  Given member ".ZPA" has a live-site session for ".ZPC" kept as var "mgrC"
  When cgpay posts "tx-form" with:
  | ssid    |*
  | %mgrC |
  Then we reply "ok" with JSON values:
  | mayPay | mayCharge | isell              |*1
  | 1      | 1         | ["lunch","dinner"] |

Scenario: The website asks what the form offers an agent who may only read
  Given member ".ZPB" has a live-site session for ".ZPC" kept as var "sessBC"
  When cgpay posts "tx-form" with:
  | ssid    |*
  | %sessBC |
  Then we reply "ok" with JSON values:
  | mayPay | mayCharge |*1
  | 0      | 0         |

# Rule: The other account is found as PHP's form finds it; paying finds only active accounts, and never the member's own.

Scenario: The website finds the account a member names
  When cgpay posts "who" with:
  | ssid   | intent | q   |*
  | %sessA | pay    | two |
  Then we reply "ok" with JSON values:
  | ok | uid  | name    |*1
  | 1  | .ZPB | Bea Two |

Scenario: The website finds a company with its list of descriptions
  When cgpay posts "who" with:
  | ssid   | intent | q    |*
  | %sessA | pay    | coco |
  Then we reply "ok" with JSON values:
  | ok | uid  | name    | selling            |*1
  | 1  | .ZPC | Coco Co | ["lunch","dinner"] |

Scenario: The website finds a member by phone
  When cgpay posts "who" with:
  | ssid   | intent | q      |*
  | %sessA | charge | +20002 |
  Then we reply "ok" with JSON values:
  | ok | uid  |*1
  | 1  | .ZPB |

Scenario: The website asks which of several accounts the member means
  When cgpay posts "who" with:
  | ssid   | intent | q   |*
  | %sessA | pay    | bea |
  Then we reply "ok" with JSON values:
  | ok | which                                                    |*1
  | 1  | [{"name":"Bea Five @ Eton, ME"},{"name":"Bea Two @ Bton, MA"}] |

Scenario: The website asks for suggestions while the member types
  When cgpay posts "who" with:
  | ssid   | intent | q   | list |*
  | %sessA | pay    | two | 1    |
  Then we reply "ok" with JSON values:
  | ok | which                           |*1
  | 1  | [{"name":"Bea Two @ Bton, MA"}] |

Scenario: Paying does not find an account that is not active yet
  When cgpay posts "who" with:
  | ssid   | intent | q    |*
  | %sessA | pay    | dee  |
  Then we reply "ok" with JSON values:
  | ok |*1
  | 0  |

Scenario: Charging finds an account that is not active yet
  When cgpay posts "who" with:
  | ssid   | intent | q    |*
  | %sessA | charge | dee  |
  Then we reply "ok" with JSON values:
  | ok | uid  |*1
  | 1  | .ZPD |

Scenario: The member names their own account
  When cgpay posts "who" with:
  | ssid   | intent | q       |*
  | %sessA | pay    | Abe One |
  Then we reply "ok" with JSON values:
  | ok | message                             |*1
  | 0  | You can't transaction with yourself. |

Scenario: The website asks with no session
  When cgpay posts "who" with:
  | ssid  | intent | q   |*
  | nope  | pay    | two |
  Then we reply "unauth" with JSON values:
  | error       |*1
  | bad-session |

# Rule: A payment or charge is checked and made as PHP's form makes it, and the member gets PHP's messages as plain text.

Scenario: The website pays a member
  When cgpay posts "pay" with:
  | ssid   | intent | uid  | amount | purpose |*
  | %sessA | pay    | .ZPB | 10     | lunch   |
  Then we reply "ok" with JSON values:
  | ok | message                |*1
  | 1  | You paid Bea Two $10. |
  And these "txs":
  | xid | created | amount | payer | payee | purpose |*
  |   1 | %today  |     10 | .ZPA  | .ZPB  | lunch   |

Scenario: The website charges a member
  When cgpay posts "pay" with:
  | ssid   | intent | uid  | amount | purpose |*
  | %sessA | charge | .ZPB | 10     | lunch   |
  Then we reply "ok" with JSON values:
  | ok | message                                                         |*1
  | 1  | You charged Bea Two $10. Your balance is unchanged, pending payment. |
  And these "tx_requests":
  | nvid | amount | payer | payee | purpose | status       |*
  |    1 |     10 | .ZPB  | .ZPA  | lunch   | %TX_PENDING  |
  And count "txs" is 0

Scenario: The website pays a member later
  When cgpay posts "pay" with:
  | ssid   | intent | uid  | amount | purpose | start   |*
  | %sessA | pay    | .ZPB | 10     | lunch   | %mdY+3d |
  Then we reply "ok" with JSON values:
  | ok |*1
  | 1  |
  And count "txs" is 0
  And these "tx_timed":
  | id | from | to   | amount | period | purpose | start    | action |*
  |  1 | .ZPA | .ZPB |     10 | once   | lunch   | %now0+3d | pay    |

Scenario: The website pays a member weekly
  When cgpay posts "pay" with:
  | ssid   | intent | uid  | amount | purpose | period | periods |*
  | %sessA | pay    | .ZPB | 10     | lunch   | week   | 1       |
  Then we reply "ok" with JSON values:
  | ok |*1
  | 1  |
  And these "txs":
  | xid | amount | payer | payee | purpose | recursId |*
  |   1 |     10 | .ZPA  | .ZPB  | lunch   |        1 |
  And these "tx_timed":
  | id | from | to   | amount | period | purpose |*
  |  1 | .ZPA | .ZPB |     10 | week   | lunch   |

Scenario: An admin who may edit transactions pays with an earlier date
  Given member ".ZPG" has admin permissions: "editTx"
  And member ".ZPG" has a live-site session for ".ZPG" kept as var "sessG"
  When cgpay posts "pay" with:
  | ssid   | intent | uid  | amount | purpose | start    |*
  | %sessG | pay    | .ZPB | 10     | lunch   | %mdY-10d |
  Then we reply "ok" with JSON values:
  | ok |*1
  | 1  |
  And these "txs":
  | xid | created   | amount | payer | payee | purpose |*
  |   1 | %now0-10d |     10 | .ZPG  | .ZPB  | lunch   |
  And count "tx_timed" is 0

Scenario: A member asks to pay with an earlier date
  When cgpay posts "pay" with:
  | ssid   | intent | uid  | amount | purpose | start    |*
  | %sessA | pay    | .ZPB | 10     | lunch   | %mdY-10d |
  Then we reply "ok" with JSON values:
  | ok | field |*1
  | 0  | start |
  And count "txs" is 0

Scenario: The website asks for a payment that is both a gift and a loan
  When cgpay posts "pay" with:
  | ssid   | intent | uid  | amount | purpose | isGift | isLoan |*
  | %sessA | pay    | .ZPB | 10     | lunch   | 1      | 1      |
  Then we reply "ok" with JSON values:
  | ok | message                                   | field |*1
  | 0  | A payment cannot be both a gift and a loan. | err   |
  And count "txs" is 0

Scenario: The website asks to pay a negative amount
  When cgpay posts "pay" with:
  | ssid   | intent | uid  | amount | purpose |*
  | %sessA | pay    | .ZPB | -5     | lunch   |
  Then we reply "ok" with JSON values:
  | ok | message                              | field  |*1
  | 0  | The amount must be a positive number. | amount |
  And count "txs" is 0

Scenario: The website asks to pay an account that is not active yet
  When cgpay posts "pay" with:
  | ssid   | intent | uid  | amount | purpose |*
  | %sessA | pay    | .ZPD | 10     | lunch   |
  Then we reply "ok" with JSON values:
  | ok | field |*1
  | 0  | uid   |
  And count "txs" is 0

Scenario: An agent who may only read asks to pay
  Given member ".ZPB" has a live-site session for ".ZPC" kept as var "sessBC"
  When cgpay posts "pay" with:
  | ssid    | intent | uid  | amount | purpose |*
  | %sessBC | pay    | .ZPA | 10     | lunch   |
  Then we reply "forbidden" with JSON values:
  | error     |*1
  | forbidden |
  And count "txs" is 0

# Rule: An account whose transactions get a category chooses one, as on PHP's form (a sponsored account only when it pays).

Scenario: The website asks what the form offers a sponsored account for charging
  Given member ".ZPB" has a live-site session for ".ZPF" kept as var "sessF"
  When cgpay posts "tx-form" with:
  | ssid   | intent |*
  | %sessF | charge |
  Then we reply "ok" with JSON values:
  | mayPay | mayCharge | hasCats | sponsored |*1
  | 1      | 0         | 1       | 1         |

Scenario: A sponsored account's payment without a category is refused
  Given member ".ZPB" has a live-site session for ".ZPF" kept as var "sessF"
  When cgpay posts "pay" with:
  | ssid   | intent | uid  | amount | purpose |*
  | %sessF | pay    | .ZPA | 10     | ads     |
  Then we reply "ok" with JSON values:
  | ok | message            | field |*1
  | 0  | Choose a category. | cat   |
  And count "txs" is 0

Scenario: A sponsored account pays with a category
  Given member ".ZPB" has a live-site session for ".ZPF" kept as var "sessF"
  When cgpay posts "pay" with:
  | ssid   | intent | uid  | amount | purpose | cat       |*
  | %sessF | pay    | .ZPA | 10     | ads     | FBO-LABOR |
  Then we reply "ok" with JSON values:
  | ok | message                |*1
  | 1  | You paid Abe One $10. |
  And these "txs":
  | xid | amount | payer | payee | purpose | cat1      |*
  |   1 |     10 | .ZPF  | .ZPA  | ads     | FBO-LABOR |

Scenario: The website finds whom a sponsored account pays, with PHP's suggestions
  Given member ".ZPB" has a live-site session for ".ZPF" kept as var "sessF"
  When cgpay posts "who" with:
  | ssid   | intent | q       | purpose |*
  | %sessF | pay    | Abe One | ads     |
  Then we reply "ok" with JSON values:
  | ok | uid  | name    | purpose |*1
  | 1  | .ZPA | Abe One | ads     |
