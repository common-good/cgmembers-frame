Feature: Bank transfers from the dashboard
AS a member using the CGPay store app or the website
I WANT to transfer money between my Common Good account and my bank from the dashboard
SO I need not open the Transfer Funds page, and can ask even while offline
# The store app sends a transfer like a transaction (/cgpay/tx), with the bank as the other account; the website uses /cgpay/transfer with the member's session.
# Both follow the Transfer Funds page's rules. /cgpay/bank-info gives the Transfer sheet what it shows; /cgpay/transfer-cancel cancels waiting requests.

Setup:
  Given members:
  | uid  | fullName | phone  | email | cc  | flags        | pass | city | state | balance | floor | bankAccount |*
  | .ZPA | Abe One  | +20001 | a@    | ccA | ok,bankOk    | Aa1  | Aton | AL    | 300     | 0     | USkk9000001 |
  | .ZPB | Bea Two  | +20002 | b@    | ccB | ok           |      | Bton | MA    | 300     | 0     |             |
  | .ZPC | Our Pub  | +20003 | c@    | ccC | ok,co,bankOk |      | Cton | CA    | 300     | 0     | USkk9000003 |
  And these "u_relations":
  | main | agent | num | permission |*
  | .ZPC | .ZPA  |   1 | manage     |
  And these "u_company":
  | uid  | coFlags   |*
  | .ZPC | sponsored |
  And member ".ZPA" has a token from server "%STAGE" kept as var "tokA"
  And member ".ZPB" has a token from server "%STAGE" kept as var "tokB"

# Rule: The bank-info answer tells the Transfer sheet the limits, the bank's account id and the transfers on the way.

Scenario: The app asks what the Transfer sheet needs
  Given these "txs2":
  | txid | payee | amount | created | completed | deposit |*
  | 11   | .ZPA  | -40    | %today  | %today    | 0       |
  When cgpay posts "bank-info" with:
  | token | actorId |*
  | %tokA | K6VMDCA |
  Then we reply "ok" with JSON values:
  | uid  | hasBank | sponsored | bankId | achMin | maxOut |*1
  | .ZPA | 1       | 0         | AAAAJV | 10     | 260    |
  And we reply "ok" with JSON values:
  | maxIn | pendingIn | pendingOut | pendingOther |*1
  | 5000  | 0         | 40         | 0            |
  And we reply "ok" with JSON values:
  | menu                                            |*1
  | ["Dashboard","History","Community","Settings"] |

Scenario: The app asks what the dashboard shows a company's manager
  When cgpay posts "bank-info" with:
  | token | actorId  |*
  | %tokA | L6VMDCC0 |
  Then we reply "ok" with JSON values:
  | uid  | menu                                                      |*1
  | .ZPC | ["Dashboard","History","Community","Company","Settings"] |

Scenario: The website asks what the Transfer sheet needs for a member with no bank
  Given member ".ZPB" has a live-site session for ".ZPB" kept as var "sessB"
  When cgpay posts "bank-info" with:
  | ssid   |*
  | %sessB |
  Then we reply "ok" with JSON values:
  | hasBank |*1
  | 0       |

# Rule: The store app asks for a transfer as a transaction with the bank, and a request sent twice makes one transfer.

Scenario: The app asks for a transfer from the bank
  When cgpay posts "tx" with:
  | token | amount | actorId | otherId | description   | created | proof                       | offline | pending |*
  | %tokA | 100    | K6VMDCA | AAAAJV  | bank transfer | %now-1h | K6VMDCA100.00AAAAJV%now-1h  | 1       | 0       |
  Then we reply "ok" with JSON values:
  | ok |*1
  | 1  |
  And these "txs2":
  | payee | amount | created | completed |*
  | .ZPA  | 100    | %now    | 0         |
  And these "tx_hdrs":
  | actorId | created |*
  | .ZPA    | %now-1h |

  When cgpay posts "tx" with:
  | token | amount | actorId | otherId | description   | created | proof                       | offline | pending |*
  | %tokA | 100    | K6VMDCA | AAAAJV  | bank transfer | %now-1h | K6VMDCA100.00AAAAJV%now-1h  | 1       | 0       |
  Then we reply "ok" with JSON values:
  | ok |*1
  | 1  |
  And count "txs2" is 1

Scenario: The app asks for a transfer to the bank
  When cgpay posts "tx" with:
  | token | amount | actorId | otherId | description   | created | proof                        | offline | pending |*
  | %tokA | -100   | K6VMDCA | AAAAJV  | bank transfer | %now    | K6VMDCA-100.00AAAAJV%now     | 0       | 0       |
  Then we reply "ok" with JSON values:
  | ok |*1
  | 1  |
  And these "txs2":
  | payee | amount |*
  | .ZPA  | -100   |
  And balances:
  | uid  | balance |*
  | .ZPA |     200 |

Scenario: The app asks for a transfer to the bank of more than the account has
  When cgpay posts "tx" with:
  | token | amount | actorId | otherId | description   | created | proof                        | offline | pending |*
  | %tokA | -400   | K6VMDCA | AAAAJV  | bank transfer | %now    | K6VMDCA-400.00AAAAJV%now     | 1       | 0       |
  Then we reply "ok" with JSON values:
  | ok | message                                                      |*1
  | 0  | The most you can transfer to your bank at this time is $300. |
  And count "txs2" is 0

Scenario: The app asks for less than the minimum transfer
  When cgpay posts "tx" with:
  | token | amount | actorId | otherId | description   | created | proof                      | offline | pending |*
  | %tokA | 5      | K6VMDCA | AAAAJV  | bank transfer | %now    | K6VMDCA5.00AAAAJV%now      | 0       | 0       |
  Then we reply "ok" with JSON values:
  | ok | message                                                              |*1
  | 0  | The amount you asked to transfer is less than the minimum ($10). |
  And count "txs2" is 0

Scenario: The app asks for a transfer for a member with no bank
  When cgpay posts "tx" with:
  | token | amount | actorId | otherId | description   | created | proof                      | offline | pending |*
  | %tokB | 100    | K6VMDCB | AAAAJV  | bank transfer | %now    | K6VMDCB100.00AAAAJV%now    | 1       | 0       |
  Then we reply "ok" with JSON values:
  | ok | message                             |*1
  | 0  | You have no bank account connected. |

Scenario: The app tries to undo a bank transfer
  When cgpay posts "tx" with:
  | token | amount | actorId | otherId | description   | created | proof                       | offline | pending |*
  | %tokA | 100    | K6VMDCA | AAAAJV  | bank transfer | %now    | K6VMDCA-100.00AAAAJV%now    | 1       | 0       |
  Then we reply "ok" with JSON values:
  | ok |*1
  | 0  |
  And count "txs2" is 0

# Rule: The website asks for a transfer with the member's session.

Scenario: The website asks for a transfer from the bank
  Given member ".ZPA" has a live-site session for ".ZPA" kept as var "sessA"
  When cgpay posts "transfer" with:
  | ssid   | amount |*
  | %sessA | 50     |
  Then we reply "ok" with JSON values:
  | ok |*1
  | 1  |
  And these "txs2":
  | payee | amount | completed |*
  | .ZPA  | 50     | 0         |

# Rule: A sponsored account chooses a category for a transfer to its bank, as on the Transfer Funds page.

Scenario: The website asks for a sponsored account's transfer to the bank without a category
  Given member ".ZPA" has a live-site session for ".ZPC" kept as var "sessC"
  When cgpay posts "transfer" with:
  | ssid   | amount |*
  | %sessC | -50    |
  Then we reply "ok" with JSON values:
  | ok | message            |*1
  | 0  | Choose a category. |
  And count "txs2" is 0

Scenario: The website asks for a sponsored account's transfer to the bank with a category
  Given member ".ZPA" has a live-site session for ".ZPC" kept as var "sessC"
  When cgpay posts "transfer" with:
  | ssid   | amount | cat       |*
  | %sessC | -50    | FBO-LABOR |
  Then we reply "ok" with JSON values:
  | ok |*1
  | 1  |
  And these "txs2":
  | payee | amount |*
  | .ZPC  | -50    |
  And these "txs":
  | xid | payee | amount | cat2      |*
  |   1 | .ZPC  | -50    | FBO-LABOR |

Scenario: The app asks for a sponsored account's transfer to the bank without a category
  When cgpay posts "tx" with:
  | token | amount | actorId  | otherId | description   | created | proof                    | offline | pending |*
  | %tokA | -50    | L6VMDCC0 | AAAAJV  | bank transfer | %now    | L6VMDCC0-50.00AAAAJV%now | 0       | 0       |
  Then we reply "ok" with JSON values:
  | ok | message            |*1
  | 0  | Choose a category. |
  And count "txs2" is 0

Scenario: The app asks for a sponsored account's transfer to the bank with a category
  When cgpay posts "tx" with:
  | token | amount | actorId  | otherId | description   | created | proof                    | offline | pending | cat       |*
  | %tokA | -50    | L6VMDCC0 | AAAAJV  | bank transfer | %now    | L6VMDCC0-50.00AAAAJV%now | 0       | 0       | FBO-LABOR |
  Then we reply "ok" with JSON values:
  | ok |*1
  | 1  |
  And these "txs2":
  | payee | amount |*
  | .ZPC  | -50    |
  And these "txs":
  | xid | payee | amount | cat2      |*
  |   1 | .ZPC  | -50    | FBO-LABOR |

# Rule: Transfers that have not gone to the bank can be canceled, one direction at a time.

Scenario: The app cancels the transfers from the bank
  Given these "txs2":
  | txid | payee | amount | created | completed | deposit |*
  | 11   | .ZPA  | 100    | %today  | 0         | 0       |
  | 12   | .ZPA  | 20     | %today  | 0         | 0       |
  | 13   | .ZPA  | -30    | %today  | %today    | 0       |
  When cgpay posts "transfer-cancel" with:
  | token | actorId | way |*
  | %tokA | K6VMDCA | in  |
  Then we reply "ok" with JSON values:
  | ok | canceled |*1
  | 1  | 2        |
  And count "txs2" is 1
