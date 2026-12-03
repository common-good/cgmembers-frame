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

# Rule: When staff turn it on, an account unused (no transaction or sign-in) for two years gets a warning, then closes a month later if still unused, has a zero balance, and staff did not write KEEP in its notes
Scenario: Closing unused accounts is turned off
  Given members have:
  | uid  | activated   | access      | idleWarned |*
  | .ZZA | %today-800d | %today-800d | %today-31d |
  And variable "idleClosing" is "0"
  When cron runs "everyDay"
  Then members have:
  | uid  | idleWarned | flags                           |*
  | .ZZA | %today-31d | member,ok,confirmed,ided,refill |
  And count "r_notices" is 0

Scenario: A member has not used the account for two years
  Given members have:
  | uid  | activated   | access      |*
  | .ZZA | %today-800d | %today-800d |
  And variable "idleClosing" is "1"
  When cron runs "everyDay"
  Then we message "idle warning" to member ".ZZA" with subs:
  | closeDate  |*
  | %mdY+30d   |
  And members have:
  | uid  | idleWarned | flags               |*
  | .ZZA | %today     | member,ok,confirmed,ided,refill |

Scenario: A warned member has still not used the account a month later
  Given members have:
  | uid  | activated   | access      | idleWarned |*
  | .ZZA | %today-800d | %today-800d | %today-31d |
  And variable "idleClosing" is "1"
  When cron runs "everyDay"
  Then we message "idle closed" to member ".ZZA" with subs: ""
  And members have:
  | uid  | flags            |*
  | .ZZA | member,confirmed,ided,refill |

Scenario: A warned member signs in before the month is up
  Given members have:
  | uid  | activated   | access     | idleWarned |*
  | .ZZA | %today-800d | %today-10d | %today-31d |
  And variable "idleClosing" is "1"
  When cron runs "everyDay"
  Then members have:
  | uid  | flags                          |*
  | .ZZA | member,ok,confirmed,ided,refill |

Scenario: An unused account the month after the warning still has a balance
  Given members have:
  | uid  | activated   | access      | idleWarned | balance |*
  | .ZZA | %today-800d | %today-800d | %today-31d | 10      |
  And variable "idleClosing" is "1"
  When cron runs "everyDay"
  Then we tell admin "idle account has a balance" with subs: ""
  And members have:
  | uid  | flags                          |*
  | .ZZA | member,ok,confirmed,ided,refill |

Scenario: Staff keep an unused account open
  Given members have:
  | uid  | activated   | access      | idleWarned | notes            |*
  | .ZZA | %today-800d | %today-800d | %today-31d | KEEP (she asked) |
  And variable "idleClosing" is "1"
  When cron runs "everyDay"
  Then members have:
  | uid  | flags                          |*
  | .ZZA | member,ok,confirmed,ided,refill |

Scenario: A member was warned less than a month ago
  Given members have:
  | uid  | activated   | access      | idleWarned |*
  | .ZZA | %today-800d | %today-800d | %today-10d |
  And variable "idleClosing" is "1"
  When cron runs "everyDay"
  Then members have:
  | uid  | flags                          |*
  | .ZZA | member,ok,confirmed,ided,refill |

Scenario: A member has a big day
  Given these "txs":
  | xid | created    | amount | payer | payee | purpose |*
  |   1 | %yesterday |    500 | .ZZB  | .ZZC  | food    |
  |   2 | %yesterday |    600 | .ZZA  | .ZZB  | stuff   |
  |   3 | %today     |   2000 | .ZZB  | .ZZA  | stuff   |
  When cron runs "biggies"
  Then we tell admin "Big Transfers on %mdY" with ray:
  | Bea Two | 1100 |
