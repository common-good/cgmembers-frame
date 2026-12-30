Feature: Categories (cats)
AS an administrator
I WANT to categorize transactions and export them to QuickBooks
SO we save a lot of time on bookkeeping

Setup:
  Given members:
  | uid  | fullName | floor | flags              |*
  | .ZZA | Abe One  |  -250 | ok,confirmed,admin |
  | .ZZB | Bea Two  |  -250 | ok,confirmed,debt  |
  | .ZZC | Our Pub  |     0 | ok,confirmed,co    |
  | .ZZF | Fox Co   |     0 | ok,confirmed,co    |
  And these "admins":
  | uid  | vKeyE     | can                                 |*
  | .ZZA | DEV_VKEYE | ach,v,panel,editTx,code,seeDeposits |
  And these "people":
  | pid | fullName |*
  | 101 | Yoyo Yot |
  | 102 | Zeta Zot |
  And member ".ZZC" is sponsored
  And these "tx_rules":
  | id        | 1            |**
  | payer     |              |
  | payerType | %REF_ANYBODY |
  | payee     | .ZZC         |
  | payeeType | %REF_ACCOUNT |
  | from      | %MATCH_PAYEE |
  | to        | cgf          |
  | action    | %ACT_SURTX   |
  | amount    | 0            |
  | portion   | .05          |
  | purpose   | %FS_NOTE     |
  | minimum   | 0            |
  | useMax    |              |
  | amtMax    |              |
  | template  |              |
  | start     | %now         |
  | end       |              |
  | code      |              |

Scenario: admin visits the Set Categories page
  When member ".ZZA" visits page "sadmin/set-cats"
  Then we show "Set Transaction Categories" with:
  | Starting Date | 202 | -01 |
  | Set Cats      | | |

Scenario: admin sets most categories and sends to QBO
  Given these "txs":
  | eid | xid | created | amount | payer      | payee | purpose | rule | type  | recursId | flags   |*
# non-member gifts to CG  
  | 201 |  21 | %now-6m |    201 | %UID_OUTER | cgf   | by CC   |      | outer |          | cc,gift |
  | 202 |  22 | %now-5m |    202 | %UID_OUTER | cgf   | by ACH  |      | outer |          | gift    |
  | 203 |  23 | %now-5m |    203 | %UID_OUTER | cgf   | by ACHs |      | outer |     2003 | gift    |
# non-member gifts to a fiscally sponsored project
  | 301 |  31 | %now-5m |    301 | %UID_OUTER | .ZZC  | by CC   |      | outer |          | cc,gift |
  | 311 |  31 | %now-5m |      9 | .ZZC       | cgf   | %FS_NOTE|  311 | aux   |          | cc,gift |
  | 321 |  31 | %now-5m |      9 | .ZZC       | cgf   | cc fee  |  312 | xfee  |          | cc,gift |
  | 302 |  32 | %now-5m |    302 | %UID_OUTER | .ZZC  | by ACH  |      | outer |          | gift    |
  | 312 |  32 | %now-5m |      9 | .ZZC       | cgf   | %FS_NOTE|  311 | aux   |          | gift    |
  | 303 |  33 | %now-5m |    303 | %UID_OUTER | .ZZC  | by ACHs |      | outer |     2003 | gift    |
  | 313 |  33 | %now-5m |      9 | .ZZC       | cgf   | %FS_NOTE|  311 | aux   |          | gift    |
# non-member payment (or gift) to some other member company (CC only)
  | 401 |  41 | %now-5m |    401 | %UID_OUTER | .ZZF  | by CC   |      | outer |          | cc      |
  | 411 |  41 | %now-5m |     12 | .ZZF       | cgf   | cc fee  |  412 | xfee  |          | cc      |
# member gifts to CG  
  | 501 |  51 | %now-5m |    501 | .ZZB       | cgf   | once    |      | prime |          | gift    |
  | 502 |  52 | %now-5m |    502 | .ZZF       | cgf   | once co |      | prime |          | gift    |
  | 503 |  53 | %now-5m |    503 | .ZZB       | .ZZF  | thing   |      | prime |          |         |
  | 513 |  53 | %now-5m |      5 | .ZZB |%UID_STEPUPS | stepup  |  513 | aux   |          |         |
  | 504 |  54 | %now-5m |    504 | %UID_REGULARS| cgf | reglars |      | prime |          | gift    |
  | 505 |  55 | %now-5m |    505 | %UID_ROUNDUPS| cgf | rounds  |      | prime |          | gift    |
  | 506 |  56 | %now-5m |    506 | %UID_CRUMBS  | cgf | crumbs  |      | prime |          | gift    |
  | 507 |  57 | %now-5m |    507 | %UID_STEPUPS | cgf | stepups |      | prime |          | gift    |
# CG expenses
  | 508 |  58 | %now-5m |    508 | cgf        | .ZZF  | grant   |      | prime |          | gift    |
  | 509 |  59 | %now-5m |    509 | cgf        | .ZZB  | labor   |      | prime |          |         |
  | 500 |  50 | %now-5m |    500 | cgf        | .ZZF  | other   |      | prime |          |         |
# member gifts to a fiscally sponsored project
  | 601 |  61 | %now-5m |    601 | .ZZB       | .ZZC  | once    |      | prime |          | gift    |
  | 611 |  61 | %now-5m |     18 | .ZZC       | cgf   | %FS_NOTE|  611 | aux   |          | gift    |
  | 602 |  62 | %now-5m |    602 | .ZZF       | .ZZC  | once co |      | prime |          | gift    |
  | 612 |  62 | %now-5m |     18 | .ZZC       | cgf   | %FS_NOTE|  611 | aux   |          | gift    |
  | 603 |  63 | %now-5m |    603 | .ZZB       | .ZZF  | thing   |      | prime |          | gift    |
  | 613 |  63 | %now-5m |     30 | .ZZB       | .ZZC  | stepup  |  613 | aux   |          | gift    |
  | 623 |  63 | %now-5m |      1 | .ZZC       | cgf   | %FS_NOTE|  611 | aux   |          | gift    |
  | 604 |  64 | %now-5m |    604 | .ZZB       | .ZZC  | regular |      | prime |     6004 | gift    |
  | 614 |  64 | %now-5m |     18 | .ZZC       | cgf   | %FS_NOTE|  611 | aux   |          | gift    |
  | 605 |  65 | %now-5m |    605 | .ZZB       | .ZZC  | non-don |      | prime |          |         |
  | 615 |  65 | %now-5m |     18 | .ZZC       | cgf   | %FS_NOTE|  611 | aux   |          |         |
# not sure 605 should be handled as a donation (but fiscally sponsored projects should not receive 
# anything but donations through CG, unless they have a separate CG account. Yes?)

# expenses of a fiscally sponsored project (most must be set by hand)
  | 709 |  79 | %now-5m |    709 | .ZZC       | .ZZB  | labor   |      | prime |          |         |
  | 700 |  70 | %now-5m |    700 | .ZZC       | .ZZB  | other   |      | prime |          |         |
# income and expenses of some other member company
  | 801 |  81 | %now-5m |    801 | .ZZB       | .ZZF  | once    |      | prime |          | gift    |
  | 800 |  80 | %now-5m |    800 | .ZZF       | .ZZB  | labor   |      | prime |          |         |

#  And these "tx_entries":
#  |  id | xid | created | amount | uid | purpose | rule | type  | recursId |*
#  |  23 |  23 | %now-5m |     10 | %UID_OUTER | cgf | don  |      | outer |     2004 |
  And these "txs2":
  | xid | payee | amount | created | deposit | completed | pid | bankAccount  | bankTxId |*
  |  21 | cgf   |    201 | %now-5m | %now-5d | %now-6d   | 101 | %NUL         | 0        |
  |  22 | cgf   |    202 | %now-5m | %now0   | %now-4m   | 102 | %T_BANK_ACCT | %now1234 |
  |  23 | cgf   |    203 | %now-5m | %now0   | %now-4m   | 102 | %T_BANK_ACCT | %now1234 |
  |  31 | .ZZC  |    301 | %now-5m | %now-4d | %now-4m   | 101 | %NUL         | 0        |
  |  32 | .ZZC  |    302 | %now-2d | %now0   | %now      | 102 | %T_BANK_ACCT | %now1234 |
  |  33 | .ZZC  |    303 | %now-2d | %now0   | %now      | 102 | %T_BANK_ACCT | %now1234 |
  |  41 | .ZZF  |    401 | %now-5m | %now-3d | %now-3m   | 101 | %NUL         | 0        |

  When member ".ZZA" submits "sadmin/set-cats" with:
  | start | %now-9m |**
  Then we say "status": "Set 39 cats."
  And we show "Set Transaction Categories" with:
  | xid | type  | me          | you         | purpose |
  |  70 | prime | Our Pub     | Bea Two     | other   |
  |  50 | prime | Common Good | Fox Co      | other   |
#  | data set is empty |
  And these "txs":
  | eid | cat1       | cat2        |*
  | 201 |            | D-ONCE      |
  | 202 |            | D-ONCE      |
  | 203 |            | D-ONCE      |
  | 301 |            | D-FBO       |
  | 311 | D-FBO      | FS-FEE      |
  | 321 | FBO-TX-FEE | TX-FEE-BACK |
  | 302 |            | D-FBO       |
  | 312 | D-FBO      | FS-FEE      |
  | 303 |            | D-FBO       |
  | 313 | D-FBO      | FS-FEE      |
  | 401 |            |             |
  | 411 |            | TX-FEE-BACK |
  | 501 |            | D-ONCE      |
  | 502 |            | D-COMPANY   |
  | 503 |            |             |
  | 513 |            |             |
  | 504 |            | D-REGULAR   |
  | 505 |            | D-ROUNDUP   |
  | 506 |            | D-CRUMB     |
  | 507 |            | D-STEPUP    |
  | 508 | CG-GRANT-ORG |             |
  | 509 | LABOR      |             |
  | 500 |            |             |
  | 601 |            | D-FBO       |
  | 611 | D-FBO      | FS-FEE      |
  | 602 |            | D-FBO       |
  | 612 | D-FBO      | FS-FEE      |
  | 603 |            |             |
  | 613 |            | D-FBO-STEPUP|
  | 623 | D-FBO      | FS-FEE      |
  | 604 |            | D-FBO       |
  | 614 | D-FBO      | FS-FEE      |
  | 605 |            | D-FBO       |
  | 615 | D-FBO      | FS-FEE      |
  | 709 | FBO-LABOR  |             |
  | 700 |            |             |
  | 801 |            |             |
  | 800 |            |             |
  When member ".ZZA" visits "qbo/op=txs"
  Then we say "error": "categorize txs" with subs:
  | xid | eid  |*
  | 50  | -500 |
  
  Given tx 50 cat 1 is "ACCOUNTING"
  And tx 70 cat 1 is "FBO-LABOR"
  Then these "txs":
  | eid | cat1       | cat2        |*
  | 500 | ACCOUNTING |             |
  | 700 | FBO-LABOR  |             |

  When member ".ZZA" visits "qbo/op=txs"
  Then QBO gets Tx "cgFund#%now0" with IN "$1,010 (4)" and OUT "$0 (0)" dated "%ymd0" with entries:
  | 1010 Debit POOL-A | 1010 Credit POOL      |
  And QBO gets Tx "cg#21":"by CC (One-time Donations) [Yoyo Yot (non-member)]" dated "%ymd-6m" with entries:
  | 201 Debit cgf     | 201 Credit D-ONCE     |
  | 201 Credit POOL   | 201 Debit PROCESSOR   |
  | 6.13 Debit TX-FEE | 6.13 Credit PROCESSOR |
  And QBO gets Tx "cg#22":"by ACH (One-time Donations) [Zeta Zot (non-member)]" dated "%ymd-5m" with entries:
  | 202 Debit cgf     | 202 Credit D-ONCE     |
  And QBO gets Tx "cg#23":"by ACHs (One-time Donations) [Zeta Zot (non-member)]" dated "%ymd-5m" with entries:
  | 203 Debit cgf     | 203 Credit D-ONCE     |
  And QBO gets Tx "cg#31":"by CC (Sponsored Donations) [Yoyo Yot (non-member)]" dated "%ymd-5m" with entries:
  | 301 Debit .ZZC    | 301 Credit D-FBO      |
  | 301 Credit POOL   | 301 Debit FBO-PROCESSOR   |
  | 9.03 Debit TX-FEE | 9.03 Credit PROCESSOR |
  | 9 Debit cgf       | 9 Credit FS-FEE       |
  | 9 Credit .ZZC     | 9 Debit D-FBO         |
  | 9 Debit cgf       | 9 Credit TX-FEE-BACK  |
  | 9 Credit .ZZC     | 9 Debit FBO-TX-FEE    |
  And QBO gets Tx "cg#32":"by ACH (Sponsored Donations) [Zeta Zot (non-member)]" dated "%ymd-5m" with entries:
  | 302 Debit .ZZC  | 302 Credit D-FBO        |
  | 9 Debit cgf     | 9 Credit FS-FEE         |
  | 9 Credit .ZZC   | 9 Debit D-FBO           |
  And QBO gets Tx "cg#33":"by ACHs (Sponsored Donations) [Zeta Zot (non-member)]" dated "%ymd-5m" with entries:
  | 303 Debit .ZZC  | 303 Credit D-FBO        |
  | 9 Debit cgf     | 9 Credit FS-FEE         |
  | 9 Credit .ZZC   | 9 Debit D-FBO           |
  And QBO gets Tx "cg#41":"by CC [Yoyo Yot (non-member)]" dated "%ymd-5m" with entries:
  | 401 Credit POOL    | 401 Debit FBO-PROCESSOR |
  | 11.93 Debit TX-FEE | 11.93 Credit PROCESSOR  |
  | 12 Debit cgf       | 12 Credit TX-FEE-BACK   |
  And QBO gets Tx "cg#50":"other [Fox Co]" dated "%ymd-5m" with entries:
  | 500 Credit cgf  | 500 Debit ACCOUNTING    |
  And QBO gets Tx "cg#51":"once [Bea Two]" dated "%ymd-5m" with entries:
  | 501 Debit cgf   | 501 Credit D-ONCE       |
  And QBO gets Tx "cg#52":"once co [Fox Co]" dated "%ymd-5m" with entries:
  | 502 Debit cgf   | 502 Credit D-COMPANY    |
  And QBO gets Tx "cg#54":"reglars [various]" dated "%ymd-5m" with entries:
  | 504 Debit cgf   | 504 Credit D-REGULAR    |
  And QBO gets Tx "cg#55":"rounds [various]" dated "%ymd-5m" with entries:
  | 505 Debit cgf   | 505 Credit D-ROUNDUP    |
  And QBO gets Tx "cg#56":"crumbs [various]" dated "%ymd-5m" with entries:
  | 506 Debit cgf   | 506 Credit D-CRUMB      |
  And QBO gets Tx "cg#57":"stepups [various]" dated "%ymd-5m" with entries:
  | 507 Debit cgf   | 507 Credit D-STEPUP     |
  And QBO gets Tx "cg#58":"grant [Fox Co]" dated "%ymd-5m" with entries:
  | 508 Credit cgf   | 508 Debit CG-GRANT-ORG   |
  And QBO gets Tx "cg#59":"labor [Bea Two]" dated "%ymd-5m" with entries:
  | 509 Credit cgf   | 509 Debit LABOR        |
  And QBO gets Tx "cg#61":"once [Bea Two]" dated "%ymd-5m" with entries:
  | 601 Debit .ZZC   | 601 Credit D-FBO       |
  | 18 Debit cgf     | 18 Credit FS-FEE       |
  | 18 Credit .ZZC   | 18 Debit D-FBO         |
  And QBO gets Tx "cg#62":"once co [Fox Co]" dated "%ymd-5m" with entries:
  | 602 Debit .ZZC   | 602 Credit D-FBO       |
  | 18 Debit cgf     | 18 Credit FS-FEE       |
  | 18 Credit .ZZC   | 18 Debit D-FBO         |
  And QBO gets Tx "cg#63":"stepup [Bea Two]" dated "%ymd-5m" with entries:
  | 30 Debit .ZZC    | 30 Credit D-FBO-STEPUP |
  | 1 Debit cgf      | 1 Credit FS-FEE        |
  | 1 Credit .ZZC    | 1 Debit D-FBO          |
  And QBO gets Tx "cg#64":"regular [Bea Two]" dated "%ymd-5m" with entries:
  | 604 Debit .ZZC   | 604 Credit D-FBO       |
  | 18 Debit cgf     | 18 Credit FS-FEE       |
  | 18 Credit .ZZC   | 18 Debit D-FBO         |
  And QBO gets Tx "cg#65":"non-don [Bea Two]" dated "%ymd-5m" with entries:
  | 605 Debit .ZZC   | 605 Credit D-FBO       |
  | 18 Debit cgf     | 18 Credit FS-FEE       |
  | 18 Credit .ZZC   | 18 Debit D-FBO         |
  And QBO gets Tx "cg#70":"other [Bea Two]" dated "%ymd-5m" with entries:
  | 700 Credit .ZZC  | 700 Debit FBO-LABOR    |
  And QBO gets Tx "cg#79":"labor [Bea Two]" dated "%ymd-5m" with entries:
  | 709 Credit .ZZC  | 709 Debit FBO-LABOR    |
  And QBO gets nothing else

# Rule: a recurring payment takes the category of the last categorized payment in its series, whichever side the account is on.
Scenario: Recurring payments follow their series
  Given these "txs":
  | eid | xid | created | amount | payer | payee | purpose   | type  | recursId | cat1       | cat2   |*
  | 101 |  11 | %now-4m |    101 | .ZZB  | .ZZC  | repay     | prime |       71 |            | D-FBO  |
  | 102 |  12 | %now-3m |    101 | .ZZB  | .ZZC  | repay     | prime |       71 |            | INVEST |
  | 103 |  13 | %now-2m |    101 | .ZZB  | .ZZC  | repay     | prime |       71 |            |        |
  | 104 |  14 | %now-3m |     50 | cgf   | .ZZF  | web host  | prime |       72 | ACCOUNTING |        |
  | 105 |  15 | %now-2m |     50 | cgf   | .ZZF  | hosting   | prime |       72 |            |        |
  | 106 |  16 | %now-2m |     60 | .ZZB  | .ZZC  | regular   | prime |       73 |            |        |
  | 107 |  17 | %now-1m |     50 | .ZZF  | cgf   | refund    | prime |       72 |            |        |
  | 108 |  18 | %now-3m |     70 | .ZZC  | .ZZB  | loan 2000 | prime |       74 | CG2CG      | CG2CG  |
  | 109 |  19 | %now-2m |     70 | .ZZC  | .ZZB  | loan 2000 | prime |       74 |            |        |
  | 110 |  20 | %now-3m |     70 | .ZZB  | .ZZC  | borrow    | prime |       75 | CG2CG      | CG2CG  |
  | 111 |  21 | %now-2m |     70 | .ZZB  | .ZZC  | borrow    | prime |       75 |            |        |
  When member ".ZZA" submits "sadmin/set-cats" with:
  | start | %now-9m |**
  Then we say "status": "Set 5 cats."
  And these "txs":
  | eid | cat1       | cat2   |*
  | 103 |            | INVEST |
  | 105 | ACCOUNTING |        |
  | 106 |            | D-FBO  |
  | 107 |            |        |
  | 109 | CG2CG      | CG2CG  |
  | 111 | CG2CG      | CG2CG  |

# Rule: a payment takes the category of the last year's payments from the same payer to the same payee for the same purpose,
# apart from dates and amounts, if those all agree.
Scenario: Payments for the same purpose get the same category
  Given these "txs":
  | eid | xid | created  | amount | payer | payee | purpose                    | type  | cat1       |*
  | 201 |  21 | %now-3m  |     40 | cgf   | .ZZF  | Cell & Internet 10/2026    | prime | ACCOUNTING |
  | 202 |  22 | %now-2m  |     41 | cgf   | .ZZF  | cell & internet, Nov. 2026 | prime | ACCOUNTING |
  | 203 |  23 | %now-1m  |     42 | cgf   | .ZZF  | Cell & Internet ($42.50)   | prime |            |
  | 204 |  24 | %now-1m  |     43 | cgf   | .ZZF  | Cell phone                 | prime |            |
  | 205 |  25 | %now-1m  |     44 | cgf   | .ZZB  | Cell & Internet            | prime |            |
  | 206 |  26 | %now-3m  |     45 | .ZZC  | .ZZB  | supplies 10/1              | prime | FBO-LABOR  |
  | 207 |  27 | %now-2m  |     46 | .ZZC  | .ZZB  | supplies 11/1              | prime | ACCOUNTING |
  | 208 |  28 | %now-1m  |     47 | .ZZC  | .ZZB  | supplies 12/1              | prime |            |
  | 209 |  29 | %now-13m |     48 | cgf   | .ZZB  | printing                   | prime | ACCOUNTING |
  | 210 |  30 | %now-1m  |     49 | cgf   | .ZZB  | printing                   | prime |            |
  | 211 |  31 | %now-3m  |     50 | cgf   | .ZZB  | 10/2026                    | prime | ACCOUNTING |
  | 212 |  32 | %now-1m  |     51 | cgf   | .ZZB  | 12/2026                    | prime |            |
  | 213 |  33 | %now-3m  |     52 | .ZZC  | .ZZF  | $2000.50 loan              | prime | CG2CG      |
  | 214 |  34 | %now-1m  |     53 | .ZZC  | .ZZF  | $3000 loan                 | prime |            |
  When member ".ZZA" submits "sadmin/set-cats" with:
  | start | %now-9m |**
  Then we say "status": "Set 2 cats."
  And these "txs":
  | eid | cat1       | cat2  |*
  | 203 | ACCOUNTING |       |
  | 204 |            |       |
  | 205 |            |       |
  | 208 |            |       |
  | 210 |            |       |
  | 212 |            |       |
  | 214 | CG2CG      | CG2CG |

# Rule: setting categories never changes one that is already set.
Scenario: A category set by hand stays
  Given these "txs":
  | eid | xid | created | amount | payer | payee | purpose  | type  | cat1 | cat2       |*
  | 301 |  41 | %now-1m |     60 | .ZZC  | cgf   | transfer | prime |      | ACCOUNTING |
  When member ".ZZA" submits "sadmin/set-cats" with:
  | start | %now-9m |**
  Then these "txs":
  | eid | cat1  | cat2       |*
  | 301 | CG2CG | ACCOUNTING |

# Rule: a sponsorship fee is a fee even when Common Good is the payer.
Scenario: Common Good pays a sponsored project
  Given members have:
  | uid | balance |*
  | cgf |    1000 |
  And these "tx_timed":
  | id | action | from | to   | amount | purpose | payerType | payer | payeeType | start   | period | periods |*
  | 8  | pay    | cgf  | .ZZC | 100    | support | anybody   |       | anybody   | %now-1d | month  | 1       |
  When cron runs "recurs"
  Then these "txs":
  | xid | type  | amount | payer | payee | purpose  | cat1  | cat2   |*
  | 1   | prime |    100 | cgf   | .ZZC  | support  | CG2CG | CG2CG  |
  | 1   | aux   |      5 | .ZZC  | cgf   | %FS_NOTE | D-FBO | FS-FEE |

Scenario: The region makes an investment
  Given these "txs":
  | eid | xid | created | amount | payer      | payee | purpose | rule | type  | recursId | flags   | cat2   |*
  | 901 |  91 | %now-5m |   -901 | %UID_OUTER | ctty  | loan    |      | outer |          |         | INVEST |
  And these "txs2":
  | xid | payee | amount | created | deposit | completed | pid | bankAccount  | bankTxId |*
  |  91 | ctty  |   -901 | %now-5m | %now-5d | %now-6d   | 101 | %NUL         | 0        |
  When member ".ZZA" submits "sadmin/set-cats" with:
  | start | %now-9m |**
  And member ".ZZA" visits "qbo/op=txs"
  Then QBO gets Tx "cg#91":"loan (CG Western MA Region Investments) [Yoyo Yot (non-member)]" dated "%ymd-5m" with entries:
  | 901 Credit ctty   | 901 Debit INVEST      |
  | 901 Debit POOL    | 901 Credit POOL-A     |

Scenario: a non-member makes a recurring ACH donation to a sponsored project
  Given these "txs":
  | eid | xid | created | amount | payer      | payee | purpose | rule | type  | recursId | flags   |*
# non-member gifts to a fiscally sponsored project
  | 302 |  32 | %now-5m |    302 | %UID_OUTER | .ZZC  | by ACH  |      | outer |          | gift    |
  | 312 |  32 | %now-5m |      9 | .ZZC       | cgf   | %FS_NOTE|  311 | aux   |          | gift    |
  | 303 |  33 | %now-5m |    303 | %UID_OUTER | .ZZC  | by ACHs |      | outer |        1 | gift    |
  | 313 |  33 | %now-5m |      9 | .ZZC       | cgf   | %FS_NOTE|  311 | aux   |          | gift    |
  And these "txs2":
  | xid | payee | amount | created | deposit | completed | pid | bankAccount  | bankTxId |*
  |  32 | .ZZC  |    302 | %now-2d | %now0   | %now      | 102 | %T_BANK_ACCT | %now1234 |
  |  33 | .ZZC  |    303 | %now-2d | %now0   | %now      | 102 | %T_BANK_ACCT | %now1234 |
  And these "tx_timed":
  | id | action | from | to   | amount | purpose | payerType | payer | payeeType | start   | period | periods |*
  | 1  | pay    | -1   | .ZZC | 303    | by ACHs | person    | 102   | anybody   | %now-5m | day    | 1       |

  When cron runs "recurs"
  And member ".ZZA" is signed in
  And member ".ZZA" scans admin card "DEV_VKEYPW"
  And member ".ZZA" visits page "sadmin/achs/date=0&mark=1&way=BOTH&balance=1"
  And member ".ZZA" submits "sadmin/set-cats" with:
  | start | %now-9m |**
  And member ".ZZA" visits "qbo/op=txs"

# Rule: a transaction QBO rejects is not marked as sent, so the next export retries it
Scenario: QBO rejects a transaction
  Given these "txs":
  | eid | xid | created | amount | payer      | payee | purpose | rule | type  | recursId | flags   | cat2   |*
  | 951 |  95 | %now-5m |   -951 | %UID_OUTER | ctty  | loan    |      | outer |          |         | INVEST |
  | 961 |  96 | %now-4m |   -961 | %UID_OUTER | ctty  | loan    |      | outer |          |         | INVEST |
  And these "txs2":
  | xid | payee | amount | created | deposit | completed | pid | bankAccount  | bankTxId |*
  |  95 | ctty  |   -951 | %now-5m | %now-5d | %now-6d   | 101 | %NUL         | 0        |
  |  96 | ctty  |   -961 | %now-4m | %now-5d | %now-6d   | 101 | %NUL         | 0        |
  And QBO rejects tx "cg#95"
  When member ".ZZA" submits "sadmin/set-cats" with:
  | start | %now-9m |**
  And member ".ZZA" visits "qbo/op=txs"
  Then we say "error": "qbo rejected" with subs:
  | doc   | msg        |*
  | cg#95 | no details |
  And QBO gets nothing else
  And these "tx_hdrs":
  | xid | flags |*
  |  95 |       |
  |  96 |       |

Scenario: QBO rejects a transaction in a bank transfer
  Given these "txs":
  | eid | xid | created | amount | payer      | payee | purpose | rule | type  | recursId | flags   | cat2   |*
  | 971 |  97 | %now-5m |    971 | %UID_OUTER | ctty  | gift    |      | outer |          |         | D-ONCE |
  | 981 |  98 | %now-4m |    981 | %UID_OUTER | ctty  | gift    |      | outer |          |         | D-ONCE |
  And these "txs2":
  | xid | payee | amount | created | deposit | completed | pid | bankAccount  | bankTxId |*
  |  97 | ctty  |    971 | %now-5m | %now0   | %now-4m   | 102 | %T_BANK_ACCT | %now1234 |
  |  98 | ctty  |    981 | %now-4m | %now0   | %now-4m   | 102 | %T_BANK_ACCT | %now1234 |
  And QBO rejects tx "cg#97"
  When member ".ZZA" submits "sadmin/set-cats" with:
  | start | %now-9m |**
  And member ".ZZA" visits "qbo/op=txs"
  Then we say "error": "qbo rejected" with subs:
  | doc   | msg        |*
  | cg#97 | no details |
  And QBO gets Tx "cgFund#%now0" with IN "$1,952 (2)" and OUT "$0 (0)" dated "%ymd0" with entries:
  | 1952 Debit POOL-A | 1952 Credit POOL |
  And QBO gets nothing else
  And these "tx_hdrs":
  | xid | flags |*
  |  97 |       |
  |  98 |       |

# Rule: an export that stopped partway resumes without sending a bank transfer to QBO twice
Scenario: QBO already has a bank transfer from an export that stopped partway
  Given these "txs":
  | eid | xid | created | amount | payer      | payee | purpose | rule | type  | recursId | flags   | cat2   |*
  | 971 |  97 | %now-5m |    971 | %UID_OUTER | ctty  | gift    |      | outer |          |         | D-ONCE |
  | 981 |  98 | %now-4m |    981 | %UID_OUTER | ctty  | gift    |      | outer |          |         | D-ONCE |
  And these "txs2":
  | xid | payee | amount | created | deposit | completed | pid | bankAccount  | bankTxId |*
  |  97 | ctty  |    971 | %now-5m | %now0   | %now-4m   | 102 | %T_BANK_ACCT | %now1234 |
  |  98 | ctty  |    981 | %now-4m | %now0   | %now-4m   | 102 | %T_BANK_ACCT | %now1234 |
  And QBO has tx "cgFund#%now0"
  When member ".ZZA" submits "sadmin/set-cats" with:
  | start | %now-9m |**
  And member ".ZZA" visits "qbo/op=txs"
  Then QBO gets Tx "cg#97":"gift (One-time Donations) [Zeta Zot (non-member)]" dated "%ymd-5m" with entries:
  | 971 Debit ctty | 971 Credit D-ONCE |
  And QBO gets Tx "cg#98":"gift (One-time Donations) [Zeta Zot (non-member)]" dated "%ymd-4m" with entries:
  | 981 Debit ctty | 981 Credit D-ONCE |
  And QBO gets nothing else
  And these "tx_hdrs":
  | xid | flags |*
  |  97 | qbok  |
  |  98 | qbok  |
