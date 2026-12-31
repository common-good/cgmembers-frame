Feature: Daily
AS a member
I WANT appropriate actions to be taken with respect to my account
SO things will be as they should be.

Setup:
  Given members:
  | uid  | fullName | address | city       | state | zip   | flags                 |*
  | .ZZA | Abe One  | 1 A St. | Greenfield | MA    | 01301 | ok,confirmed,refill   |
  | .ZZB | Bea Two  | 2 B St. | Greenfield | MA    | 01301 | ok,confirmed,cashoutW |
  | .ZZC | Cor Pub  | 3 C St. | Ctown      | CT    | 03000 | ok,co,confirmed       |
  And these "people":
  | pid | fullName | address | city       | state | zip   |*
  | 1   | Dot Four | 4 D St. | Greenfield | MA    | 01301 |
  
Scenario: Geoposition gets calculated
  When cron runs "periodic"
  Then members have:
  | uid  | latitude  | longitude |*
  | .ZZA | %GFLD_LAT | %GFLD_LON |
  And these "people":
  | pid  | latitude  | longitude |*
  | 1    | %GFLD_LAT | %GFLD_LON |

# Rule: A quiet account gets no notice about it
Scenario: A member has had no transactions for 90 days
  Given these "txs":
  | xid | created    | amount | payer | payee | purpose |*
  |   1 | %today-90d |     10 | .ZZA  | .ZZC  | food    |
  When cron runs "everyDay"
  Then count "r_notices" is 0

Scenario: A member has a big day
  Given these "txs":
  | xid | created    | amount | payer | payee | purpose |*
  |   1 | %yesterday |    500 | .ZZB  | .ZZC  | food    |
  |   2 | %yesterday |    600 | .ZZA  | .ZZB  | stuff   |
  |   3 | %today     |   2000 | .ZZB  | .ZZA  | stuff   |
  When cron runs "biggies"
  Then we tell admin "Big Transfers on %mdY" with ray:
  | Bea Two | 1100 |

# Rule: Every day, a cached balance that differs from the account's transactions is fixed, and staff get one list of the fixes
Scenario: A member's cached balance is wrong
  Given these "txs":
  | xid | created    | amount | payer | payee | purpose |*
  |   1 | %yesterday |     40 | .ZZA  | .ZZC  | food    |
  And members have:
  | uid  | balance |*
  | .ZZA | 50      |
  When cron runs "checkBalances"
  Then members have:
  | uid  | balance |*
  | .ZZA | -40     |
  | .ZZC | 40      |
  And we tell tech "Balances fixed" with subs: ""

Scenario: Every cached balance is right
  Given these "txs":
  | xid | created    | amount | payer | payee | purpose |*
  |   1 | %yesterday |     40 | .ZZA  | .ZZC  | food    |
  When cron runs "checkBalances"
  Then members have:
  | uid  | balance |*
  | .ZZA | -40     |
  | .ZZC | 40      |
  And we do not tell admin "Balances fixed"

# Rule: A queued task is done and taken off the queue in one transaction, so no task may end the transaction itself
Scenario: Cron works out how closely members are related
  When cron runs queued task "setNear"
  Then we email staff "cron task failed" "0" times
  And count "r_near" is 1
  When cron runs queued task "setNear"
  Then we email staff "cron task failed" "0" times
  And count "r_near" is 1

Scenario: The daily cron ends
  When cron runs queued task "END"
  Then we email staff "cron task failed" "0" times
  And we email staff "cron end" "1" times
  And count "queue" is 0
