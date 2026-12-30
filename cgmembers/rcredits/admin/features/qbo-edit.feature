Feature: Edit QuickBooks journal entries (qbo-edit)
AS an administrator
I WANT to correct a QuickBooks journal entry with a one-line command
SO the books are right without adjusting entries

# QuickBooks itself is not reached here: these scenarios check what we would send to it.

Setup:
  Given members:
  | uid  | fullName | floor | flags        |*
  | .ZZB | Bea Two  |  -250 | ok,confirmed |
  And these "txs":
  | eid | xid | created | amount | payer | payee | purpose | type  | flags | cat2   |*
  | 511 |  51 | %now-5m |    501 | .ZZB  | cgf   | once    | prime | gift  | D-ONCE |
  And QBO has these entries:
  | id | doc    | date       | memo  | line1               | line2                 | line3             |*
  | 11 | jan1   | 2024-07-01 | rent  | Debit 25 ACCOUNTING | Credit 20 POOL-A      | Credit 5 POOL     |
  | 12 | twice  | 2024-07-02 | twin  | Debit 9 ACCOUNTING  | Credit 9 POOL-A       |                   |
  | 13 | twice  | 2024-07-02 | twin  | Debit 9 ACCOUNTING  | Credit 9 POOL-A       |                   |

# Rule: a change is only shown, unless we say to do it
Scenario: we show a journal entry
  When we do "showJE" to QBO entry "jan1"
  Then QBO output includes "Id 11, SyncToken 0, 2024-07-01, DocNumber jan1"
  And QBO output includes "Memo: rent"
  And QBO output includes "1. Debit 25.00 Professional Fees: Accounting Services (201) - old"
  And QBO output includes "3. Credit 5.00"

Scenario: we try out a change
  When we try "editJE" to QBO entry "jan1" with:
  | field    | value     |*
  | date     | 6/30/2024 |
  | 2 amount | 15        |
  | 3 amount | 10        |
  Then QBO output includes "BEFORE: Id 11, SyncToken 0, 2024-07-01"
  And QBO output includes "2. Credit 20.00"
  And QBO output includes "AFTER: Id 11, SyncToken 0, 2024-06-30"
  And QBO output includes "2. Credit 15.00"
  And QBO output includes "DRY RUN: nothing was sent to QBO."
  And QBO has these entries:
  | id | doc  | date       | memo | line1               | line2            | line3         |*
  | 11 | jan1 | 2024-07-01 | rent | Debit 25 ACCOUNTING | Credit 20 POOL-A | Credit 5 POOL |

Scenario: we change a journal entry
  When we do "editJE" to QBO entry "11" with:
  | field         | value                             |*
  | date          | 6/30/2024                         |
  | doc           | jan2                              |
  | memo          | June rent                         |
  | 1 account     | Computer Services                 |
  | 1 amount      | 30.5                              |
  | 2 type        | debit                             |
  | 2 account     | 176                               |
  | 2 description | new                               |
  | 3             | delete                            |
  | add           | credit 50.50 Petty Cash           |
  Then QBO output includes "NOW IN QBO: Id 11"
  And QBO output includes "2. Debit 20.00 Office (176) - new"
  And QBO has these entries:
  | id | doc  | date       | memo      | line1               | line2            | line3                 |*
  | 11 | jan2 | 2024-06-30 | June rent | Debit 30.50 COMPUTER | Debit 20 176    | Credit 50.50 151      |

# Rule: a new or changed entry must make sense, or nothing is sent
Scenario: we try to send a bad change
  When we do "editJE" to QBO entry "jan1" with:
  | field    | value |*
  | 1 amount | 26    |
  Then QBO output includes "Debits (26.00) do not equal credits (25.00)."
  When we do "editJE" to QBO entry "jan1" with:
  | field     | value     |*
  | 1 account | Nonesuch  |
  Then QBO output includes "QBO has no account"
  When we do "editJE" to QBO entry "jan1" with:
  | field     | value     |*
  | 1 account | Insurance |
  Then QBO output includes "could be any of these accounts"
  When we do "editJE" to QBO entry "jan1" with:
  | field    | value |*
  | 4 amount | 26    |
  Then QBO output includes "There is no line or field"
  When we do "editJE" to QBO entry "jan1" with:
  | field | value     |*
  | date  | 2/30/2024 |
  Then QBO output includes "is not a date."
  When we do "editJE" to QBO entry "jan1" with:
  | field | value |*
  | doc   | twice |
  Then QBO output includes "QBO already has a journal entry twice."
  And QBO has these entries:
  | id | doc  | date       | memo | line1               | line2            | line3         |*
  | 11 | jan1 | 2024-07-01 | rent | Debit 25 ACCOUNTING | Credit 20 POOL-A | Credit 5 POOL |

Scenario: QBO rejects a change
  Given QBO rejects entry "jan1"
  When we do "editJE" to QBO entry "jan1" with:
  | field | value |*
  | memo  | new   |
  Then QBO output includes "rejected"
  And QBO has these entries:
  | id | doc  | date       | memo | line1               | line2            | line3         |*
  | 11 | jan1 | 2024-07-01 | rent | Debit 25 ACCOUNTING | Credit 20 POOL-A | Credit 5 POOL |

Scenario: we create a journal entry
  When we try "newJE" to QBO entry "" with:
  | field | value               |*
  | date  | 6/30/2025           |
  | doc   | fy25x               |
  | add   | debit 7 ACCOUNTING  |
  | add   | credit 7 POOL-A     |
  Then QBO output includes "TO ADD: Id (new)"
  And QBO has 3 entries
  When we do "newJE" to QBO entry "" with:
  | field | value               |*
  | date  | 6/30/2025           |
  | doc   | fy25x               |
  | add   | debit 7 ACCOUNTING  |
  | add   | credit 7 POOL-A     |
  Then QBO has 4 entries
  And QBO has these entries:
  | id | doc   | date       | memo | line1              | line2           | line3 |*
  | 14 | fy25x | 2025-06-30 |      | Debit 7 ACCOUNTING | Credit 7 POOL-A |       |

# Rule: when two entries have the same number, we must say which by its QBO Id
Scenario: we delete one of two entries with the same number
  When we do "delJE" to QBO entry "twice"
  Then QBO output includes "QBO has more than one journal entry twice. Use one of these Ids instead: 12, 13"
  And QBO has 3 entries
  When we try "delJE" to QBO entry "13"
  Then QBO output includes "TO DELETE: Id 13"
  And QBO has 3 entries
  When we do "delJE" to QBO entry "13"
  Then QBO output includes "QBO entry 13 deleted."
  And QBO has 2 entries

# Rule: a change must not make QuickBooks differ from cg, unless we insist
Scenario: we change an entry that came from cg
  Given QBO has these entries:
  | id | doc   | date    | memo | line1         | line2             |*
  | 21 | cg#51 | %ymd-5m | once | Debit 501 195 | Credit 501 D-ONCE |
  When we try "editJE" to QBO entry "cg#51" with:
  | field    | value |*
  | 1 amount | 500   |
  | 2 amount | 500   |
  Then QBO output includes "AFTER: Id 21"
  And QBO output includes "REFUSED: this would make QBO differ from cg."
  And QBO output includes "One-time Donations (234) - cg has credit 501.00, QBO would have credit 500.00"
  When we do "editJE" to QBO entry "cg#51" with:
  | field     | value  |*
  | 2 account | Grants |
  Then QBO output includes "One-time Donations (234) - cg has credit 501.00, QBO would have nothing"
  When we do "editJE" to QBO entry "cg#51" with:
  | field | value     |*
  | date  | 6/30/2024 |
  Then QBO output includes "QBO would have 2024-06-30"
  When we do "editJE" to QBO entry "cg#51" with:
  | field | value |*
  | doc   | other |
  Then QBO output includes "cg#51: cg has it and QBO would not"
  When we do "delJE" to QBO entry "cg#51"
  Then QBO has these entries:
  | id | doc   | date    | memo | line1         | line2             |*
  | 21 | cg#51 | %ymd-5m | once | Debit 501 195 | Credit 501 D-ONCE |
  When we do "editJE" to QBO entry "cg#51" with:
  | field | value |*
  | memo  | gift  |
  Then QBO has these entries:
  | id | doc   | date    | memo | line1         | line2             |*
  | 21 | cg#51 | %ymd-5m | gift | Debit 501 195 | Credit 501 D-ONCE |
  When we insist on "editJE" to QBO entry "cg#51" with:
  | field | value     |*
  | date  | 6/30/2024 |
  Then QBO has these entries:
  | id | doc   | date       | memo | line1         | line2             |*
  | 21 | cg#51 | 2024-06-30 | gift | Debit 501 195 | Credit 501 D-ONCE |

Scenario: we correct an entry that already differs from cg
  Given QBO has these entries:
  | id | doc   | date       | memo | line1         | line2             |*
  | 21 | cg#51 | 2024-06-30 | once | Debit 501 195 | Credit 501 159    |
  When we do "editJE" to QBO entry "cg#51" with:
  | field     | value  |*
  | 2 account | D-ONCE |
  Then QBO has these entries:
  | id | doc   | date       | memo | line1         | line2             |*
  | 21 | cg#51 | 2024-06-30 | once | Debit 501 195 | Credit 501 D-ONCE |

Scenario: we delete an extra copy of an entry that came from cg
  Given QBO has these entries:
  | id | doc   | date    | memo | line1         | line2             |*
  | 21 | cg#51 | %ymd-5m | once | Debit 501 195 | Credit 501 D-ONCE |
  | 22 | cg#51 | %ymd-5m | once | Debit 501 195 | Credit 501 D-ONCE |
  When we do "delJE" to QBO entry "22"
  Then QBO has 1 entries
  When we do "delJE" to QBO entry "21"
  Then QBO output includes "cg#51: cg has it and QBO would not"
  And QBO has 1 entries

Scenario: we create an entry with a cg number
  When we do "newJE" to QBO entry "" with:
  | field | value             |*
  | date  | %ymd-5m           |
  | doc   | cg#52             |
  | add   | debit 501 195     |
  | add   | credit 501 D-ONCE |
  Then QBO output includes "cg#52: cg would not send it"
  And QBO has 3 entries
  When we do "newJE" to QBO entry "" with:
  | field | value             |*
  | date  | %ymd-5m           |
  | doc   | cg#51             |
  | add   | debit 501 195     |
  | add   | credit 501 D-ONCE |
  Then QBO has 4 entries

Scenario: we change a batch of bank transfers
  Given these "txs2":
  | xid | payee | amount | created | deposit | completed | pid | bankAccount  | bankTxId |*
  |  51 | cgf   |    501 | %now-5m | %now0   | %now-4m   |     | %T_BANK_ACCT | %now1234 |
  And QBO has these entries:
  | id | doc          | date  | memo   | line1            | line2           |*
  | 31 | cgFund#%now0 | %ymd0 | single | Debit 501 POOL-A | Credit 501 POOL |
  When we do "delJE" to QBO entry "31"
  Then QBO output includes "cg has it and QBO would not"
  And QBO has 1 entries
  When we do "editJE" to QBO entry "31" with:
  | field | value |*
  | memo  | batch |
  Then QBO has these entries:
  | id | doc          | date  | memo  | line1            | line2           |*
  | 31 | cgFund#%now0 | %ymd0 | batch | Debit 501 POOL-A | Credit 501 POOL |
