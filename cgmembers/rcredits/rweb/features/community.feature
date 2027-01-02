Feature: Statistics
AS a member
I WANT accurate, up-to-date system statistics
SO I can see how well the rCredits system is doing for myself, for my ctty, and for the world.
#   r floor rewards usd minimum maximum 
#   signup rebate bonus inflation grant loan fine maxRebate
#   balance (-r) demand (minimum - r)

Setup:
  Given members:
  | uid  | fullName   | flags | jid   | minimum | floor | created   | activated |*
  | .ZZA | Abe One    | ok,admin | 0     |       5 |     0 | %today-6m | %today-5m |
  | .ZZB | Bea Two    | ok    | .ZZD  |    1000 |   -20 | %today-5w | %today-4w |
  | .ZZC | Corner Pub | ok,co | 0     |    2000 |    10 | %today-4w | %today-3w |
  | .ZZD | Dee Four   | ok    | .ZZB  |    1000 |   -20 | %today-5w | %today-4w |
  And these "u_relations":
  | main | agent | permission |*
  | .ZZA | .ZZB  | buy        |
  | .ZZB | .ZZA  | read       |
  | .ZZC | .ZZB  | buy        |
  | .ZZC | .ZZA  | sell       |
  | .ZZB | .ZZD  | joint      |
  | .ZZD | .ZZB  | joint      |
  And these "tx_timed":
  | id | action | start     | end | amount | from | to   | period | purpose |*
  |  1 | pay    | %today-8m |     |     12 | .ZZC | .AAB | year   | gift    |
  And these "txs2":
  | txid | payee | amount | created    | completed  |*
  |  100 | .ZZA  |   1000 | %today-20d | %today-13d |
  |  101 | .ZZB  |   2000 | %today-21d | %today-14d |
  |  102 | .ZZC  |   3050 | %today-22d | %today-15d |
  |  103 | .ZZC  |    -50 | %today-12d | %today-12d |
  # txs #1,2,3,4
  Then balances:
  | uid  | balance |*
  | ctty |       0 |
  | .ZZA |    1000 |
  | .ZZB |    2000 |
  | .ZZC |    3000 |
  | .ZZD |    2000 |
  Given these "txs": 
  | xid | created   | amount | payer | payee | purpose | goods      |*
  |   6 | %today-3m |     10 | .ZZB | .ZZA | cash E  | %FOR_USD   |
  |   7 | %today-3m |    100 | .ZZC | .ZZA | usd F   | %FOR_USD   |
  |   8 | %today-3m |    240 | .ZZA | .ZZB | what G  | %FOR_GOODS |
#  And statistics get set "%tomorrow-1m"
  And these "txs": 
  | xid | created   | amount | payer | payee | purpose | goods      | channel  | flags |*
  |  15 | %today-2w |     50 | .ZZB  | .ZZC  | p2b     | %FOR_GOODS | %TX_WEB  |       |
  |  18 | %today-1w |    120 | .ZZA  | .ZZC  | this Q  | %FOR_GOODS | %TX_WEB  |       |
  |  23 | %today-6d |    100 | .ZZA  | .ZZB  | real V  | %FOR_GOODS | %TX_WEB  |       |
  |  27 | %today-2d |      4 | ctty  | .ZZA  | grant   | %FOR_GOODS | %TX_WEB  |       |
  |  28 | %today-2d |      5 | ctty  | .ZZD  | loan    | %FOR_USD   | %TX_WEB  |       |
  |  29 | %today-2d |     -6 | ctty  | .ZZC  | fine    | %FOR_GOODS | %TX_WEB  |       |
  |  30 | %today-1d |    100 | .ZZC  | .ZZA  | payroll | %FOR_GOODS | %TX_WEB  |       |
  |  33 | %today-1d |      1 | .ZZC  | .AAB  | gift    | %FOR_GOODS | %TX_CRON | gift  |
  Then balances:
  | uid  | balance |*
  | ctty |   -3.00 |
  | .ZZA |  754.00 |
  | .ZZB | 2285.00 |
  | .ZZC | 2963.00 |
  | .ZZD | 2285.00 |
  | .AAB |    1.00 |

Scenario: cron calculates the statistics
# Except for dollars in and out and payment totals, the statistics leave out the communities' own accounts
  When cron runs "cttyStats"
  Then these "r_stats":
  | ctty         |         0 |**
  | created      | %daystart |
  | pAccts       |         3 |
  | bAccts       |         2 |
  | newbs        |         0 |
  | aAccts       |         3 |
  | aCos         |         2 |
  | closed       |         0 |
  | joined       |         3 |
  | started      |         0 |
  | kept         |         0 |
  | top10        |   6003.00 |
  | orgs         |         0 |
  | orgBals      |         0 |
  | balsPos      |   6003.00 |
  | balsNeg      |      0.00 |
  | balsPosCount |         4 |
  | balsNegCount |         0 |
  | topN         |   6002.00 |
  | botN         |   3040.00 |
  | floors       |    -10.00 |
  | p2b          |    170.00 |
  | b2b          |      7.00 |
  | b2p          |    104.00 |
  | p2p          |    340.00 |
  | p2bCount     |         2 |
  | b2bCount     |         2 |
  | b2pCount     |         2 |
  | p2pCount     |         2 |
  | cashs        |    115.00 |
  | cashsCount   |         3 |
  | usdIn        |   6050.00 |
  | usdOut       |    -50.00 |
  | usdInCount   |         3 |
  | usdOutCount  |         1 |
  | payees       |      1.67 |
  | basket       |     85.00 |
  | gifts        |      1.00 |
  | invites      |         0 |

  When member ".ZZA" visits page "community/graphs"
  Then we show "Statistics" with:
#  | Community: | Seedpack |
  |~Active: | 5 |
  |~CG Growth: | 3 members + 2 co |
  |~Dollar Pool: | $6,000 |
#  |~CG | $6,002 |
  |~Circulation Velocity: | 6.4% per mo. |
  |~Monthly Bank Transfers | $6,000 (net) |
  |~Monthly Transactions | 8 @ $48.25 |
# 2 members and 2 companies -- including CGF
  
#  | Accounts        | 5 (3 personal, 2 companies) — up 5 from a month ago |
#  | rCredits issued | $835.90r — up $835.90r from a month ago |
#  | | signup: $750r, inflation adjustments: $6r, rebates/bonuses: $70.90r, grants: $4r, loans: $5r, fees: $-6r |
#  | Demand          | $5,999.75 — up $5,999.75 from a month ago |
#  | Total funds     | $835.90r + $5,999.75us = $6,835.65 |
#  | | including about $6,564.65 in savings = 109.4% of demand (important why?) |
#  | Banking / mo    | $6,050us (in) - $50us (out) - $0.25 (fees) = +$5,999.75us (net) |
#  | Purchases / mo  | 4 ($271) / mo = $54.20 / acct |
#  | p2p             | 0 ($0) / mo = $0 / acct |
#  | p2b             | 2 ($170) / mo = $56.67 / acct |
#  | b2b             | 1 ($1) / mo = $0.50 / acct |
#  | b2p             | 1 ($100) / mo = $50 / acct |
#  | Velocity        | 4.0% per month |

Scenario: a reversed payment counts as nothing
  Given these "txs": 
  | xid | created   | amount | payer | payee | purpose | goods      | channel | reversesXid |*
  |  40 | %today-5d |    500 | .ZZA  | .ZZC  | oops    | %FOR_GOODS | %TX_WEB |             |
  |  41 | %today-4d |   -500 | .ZZA  | .ZZC  | oops    | %FOR_GOODS | %TX_WEB |          40 |
  When cron runs "cttyStats"
  Then these "r_stats":
  | ctty | created   | p2b    | p2bCount | basket | payees | balsPos |*
  |    0 | %daystart | 170.00 |        2 |  85.00 |   1.67 | 6003.00 |

Scenario: accounts come and go
  Given members:
  | uid  | fullName | flags | created    | activated  |*
  | .ZZE | Eve Five | ok    | %today-3m  | %today-45d |
  | .ZZF | Flo Six  | ok    | %today-3m  | %today-45d |
  | .ZZG | Guy Seven |      | %today-3y  | %today-2y  |
  | .ZZH | Hal Eight |      | %today-3m  |          0 |
  | .ZZI | Ida Nine |       | %today-3y  |          0 |
  And members have:
  | uid  | coFlags   |*
  | .ZZC | sponsored |
  And these "txs": 
  | xid | created    | amount | payer | payee | purpose | goods      | channel |*
  |  50 | %today-13m |      1 | .ZZA  | .ZZB  | old     | %FOR_GOODS | %TX_WEB |
  |  51 | %today-13m |      1 | .ZZG  | .ZZB  | old     | %FOR_GOODS | %TX_WEB |
  |  52 | %today-40d |      2 | .ZZE  | .ZZB  | first   | %FOR_GOODS | %TX_WEB |
  |  53 | %today-2d  |      2 | .ZZF  | .ZZB  | late    | %FOR_GOODS | %TX_WEB |
  When cron runs "cttyStats"
  Then these "r_stats":
  | ctty | created   | newbs | closed | joined | started |  kept | orgs | orgBals |*
  |    0 | %daystart |     1 |      1 |      3 |       1 | 66.67 |    1 | 2963.00 |

Scenario: a community has enough accounts to show statistics for
  Given a community "-2" with members ".ZZA .ZZB .ZZD"
  When cron runs "cttyStats"
  Then these "r_stats":
  | ctty | created   | pAccts | bAccts | aAccts | aCos | balsPos | cgIn   | cgOut   | gifts |*
  |   -2 | %daystart |      3 |      0 |      3 |    0 | 3039.00 | 209.00 | -170.00 |  0.00 |
  And count "r_stats" is 5
  When member ".ZZA" visits page "community/chart/ctty=-2&chart=funds&selectable=1"
  Then we exit with a page that has:
  | <option value="-2" selected> |
  | data-ctty="-2"               |

Scenario: someone not signed in asks for a community's chart
  Given a community "-2" with members ".ZZA .ZZB .ZZD"
  When someone visits "community/chart/ctty=-2&chart=funds&selectable=1"
  Then we exit with a page that has:
  | data-ctty="0" |

# Rule: the member site draws its own charts, so they do not depend on any other site

Scenario: someone looks at a chart
  When someone visits "community/chart/ctty=0&chart=growth&selectable=1"
  Then we exit with a page that has:
  | <option value="growth" selected>Growth</option> |
  | id="ctty"                                       |
  | data-chart="growth"                             |
  | "growthData":[[                                 |
  | Download by Month                               |

Scenario: someone asks for a chart that does not exist
  When someone visits "community/chart/ctty=junk&chart=junk&selectable=junk"
  Then we exit with a page that has:
  | data-ctty="0" data-chart="members" data-selectable="1" |

Scenario: a help page includes a chart
  When someone visits "help/velocity"
  Then the page includes the chart "velocity"
