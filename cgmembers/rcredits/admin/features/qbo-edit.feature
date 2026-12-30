Feature: Edit QuickBooks journal entries (qbo-edit)
AS an administrator
I WANT to correct a QuickBooks journal entry with a one-line command
SO the books are right without adjusting entries

# QuickBooks itself is not reached here: these scenarios check what we would send to it.

Setup:
  Given QBO has these entries:
  | id | doc    | date       | memo  | line1               | line2                 | line3             |*
  | 11 | cg#1   | 2024-07-01 | rent  | Debit 25 ACCOUNTING | Credit 20 POOL-A      | Credit 5 POOL     |
  | 12 | twice  | 2024-07-02 | twin  | Debit 9 ACCOUNTING  | Credit 9 POOL-A       |                   |
  | 13 | twice  | 2024-07-02 | twin  | Debit 9 ACCOUNTING  | Credit 9 POOL-A       |                   |

# Rule: a change is only shown, unless we say to do it
Scenario: we show a journal entry
  When we do "showJE" to QBO entry "cg#1"
  Then QBO output includes "Id 11, SyncToken 0, 2024-07-01, DocNumber cg#1"
  And QBO output includes "Memo: rent"
  And QBO output includes "1. Debit 25.00 Professional Fees: Accounting Services (201) - old"
  And QBO output includes "3. Credit 5.00"

Scenario: we try out a change
  When we try "editJE" to QBO entry "cg#1" with:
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
  | 11 | cg#1 | 2024-07-01 | rent | Debit 25 ACCOUNTING | Credit 20 POOL-A | Credit 5 POOL |

Scenario: we change a journal entry
  When we do "editJE" to QBO entry "11" with:
  | field         | value                             |*
  | date          | 6/30/2024                         |
  | doc           | cg#2                              |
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
  | 11 | cg#2 | 2024-06-30 | June rent | Debit 30.50 COMPUTER | Debit 20 176    | Credit 50.50 151      |

# Rule: a new or changed entry must make sense, or nothing is sent
Scenario: we try to send a bad change
  When we do "editJE" to QBO entry "cg#1" with:
  | field    | value |*
  | 1 amount | 26    |
  Then QBO output includes "Debits (26.00) do not equal credits (25.00)."
  When we do "editJE" to QBO entry "cg#1" with:
  | field     | value     |*
  | 1 account | Nonesuch  |
  Then QBO output includes "QBO has no account"
  When we do "editJE" to QBO entry "cg#1" with:
  | field     | value     |*
  | 1 account | Insurance |
  Then QBO output includes "could be any of these accounts"
  When we do "editJE" to QBO entry "cg#1" with:
  | field    | value |*
  | 4 amount | 26    |
  Then QBO output includes "There is no line or field"
  When we do "editJE" to QBO entry "cg#1" with:
  | field | value     |*
  | date  | 2/30/2024 |
  Then QBO output includes "is not a date."
  When we do "editJE" to QBO entry "cg#1" with:
  | field | value |*
  | doc   | twice |
  Then QBO output includes "QBO already has a journal entry twice."
  And QBO has these entries:
  | id | doc  | date       | memo | line1               | line2            | line3         |*
  | 11 | cg#1 | 2024-07-01 | rent | Debit 25 ACCOUNTING | Credit 20 POOL-A | Credit 5 POOL |

Scenario: QBO rejects a change
  Given QBO rejects entry "cg#1"
  When we do "editJE" to QBO entry "cg#1" with:
  | field | value |*
  | memo  | new   |
  Then QBO output includes "rejected"
  And QBO has these entries:
  | id | doc  | date       | memo | line1               | line2            | line3         |*
  | 11 | cg#1 | 2024-07-01 | rent | Debit 25 ACCOUNTING | Credit 20 POOL-A | Credit 5 POOL |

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
