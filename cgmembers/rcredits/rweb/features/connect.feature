Feature: Connect a Bank Account
AS a member
I WANT to connect my bank account to my Common Good account
SO I can transfer funds easily to and/or fro

Setup:
  Given the node app is off
  And members:
  | uid  | fullName | minimum | floor | flags      | risks   | bankAccount |*
  | .ZZA | Abe One  |       0 |   -20 | ok,debt    |         |             |

Scenario: A member connects a bank account during signup
  When member ".ZZA" visits page "settings/fund"
  Then we show "Connect a Checking Account" with:
  | Routing |
  | Account |
  | Refills |

#  # plus these hidden fields that appear when user selects Connect Yes:
#  # (also the Save button changes to Connect)
#  | Routing: | | |
#  | Account: | | |
#  | Again:   | | |
#  | Refills: | No | Yes |
#  # plus these hidden fields that appear when user selects Refills Yes:
#  | Target Bal:   | | |
#  | Min Transfer: | | |
#  | Save Weekly:  | | |

  When member ".ZZA" completes form "settings/fund" with values:
  | op      | connect | routingNumber | bankAccount | bankAccount2 | refills | chox |*
  | Connect |       0 | %DEV_ROUTING  | 1234        | 1234         |       0 |    3 |
  And member ".ZZA" visits page "settings/fund"
  Then we show "Banking Settings" with:
  | Account: | xxxxxx1234 | |
  | Refills: | No | Yes |
  | Save     | | |
  
Scenario: A member connects a bank account later
  Given member ".ZZA" visits page "settings/fund"
  And step done "fund"
  When member ".ZZA" visits page "settings/fund"
  Then we show "Connect a Checking Account" with:
  | Connect:               | No | Yes |
  | Save                   | | |

#  # plus these hidden fields that appear when user selects Connect Yes:
#  # (also the Save button changes to Connect)
#  | Routing: | | |
#  | Account: | | |
#  | Again:   | | |
#  | Refills: | No | Yes |
#  # plus these hidden fields that appear when user selects Refills Yes:
#  | Target Bal:   | | |
#  | Min Transfer: | | |
#  | Save Weekly:  | | |

  When member ".ZZA" completes form "settings/fund" with values:
  | op      | connect | routingNumber | bankAccount | bankAccount2 | refills | chox |*
  | Connect |       1 | %DEV_ROUTING  | 1234        | 1234         |       0 |    2 |
  And member ".ZZA" visits page "settings/fund"
  Then we show "Banking Settings" with:
  | Account: | xxxxxx1234 | |
  | Refills: | No | Yes |
  | Save     | | |
  
Scenario: An active member connects a bank account with a bad routing number
  Given member ".ZZA" has "person" steps done: "signup agree fund"
  When member ".ZZA" visits page "settings/fund"
  Then we show "Connect a Checking Account" with:
  | Connect | No | Yes |

  When member ".ZZA" completes form "settings/fund" with values:
  | op      | connect | routingNumber | bankAccount | bankAccount2 | refills | chox |*
  | Connect |       1 | 987654321     | 1234        | 1234         |       0 |    2 |
  Then we say "error": "bad routing number"
  
# Rule: A target balance means nothing without a bank: removing the bank clears it, and a leftover one can be cleared on Settings / Bank
Scenario: A member removes a bank connection
  Given members have:
  | uid  | bankAccount         | minimum | saveWeekly | flags            |*
  | .ZZA | USkk211870281123456 |     100 |          5 | ok,debt,refill   |
  When member ".ZZA" completes form "settings/fund" with values:
  | op     |*
  | remove |
  Then members have:
  | uid  | minimum | saveWeekly |*
  | .ZZA |       0 |          0 |

Scenario: A member with no bank sees a leftover target balance and clears it
  Given members have:
  | uid  | minimum | saveWeekly |*
  | .ZZA |     100 |          5 |
  And member ".ZZA" has "person" steps done: "signup agree fund"
  When member ".ZZA" visits page "settings/fund"
  Then we show "Connect a Checking Account" with:
  | Target Bal: | $100 (plus $5 weekly) | Clear |
  | Connect:    | No | Yes |
  When member ".ZZA" completes form "settings/fund" with values:
  | op    |*
  | clear |
  Then we say "status": "info saved"
  And members have:
  | uid  | minimum | saveWeekly |*
  | .ZZA |       0 |          0 |

Scenario: A member with no bank and no target sees no target
  Given member ".ZZA" has "person" steps done: "signup agree fund"
  When member ".ZZA" visits page "settings/fund"
  Then we show "Connect a Checking Account" with:
  | Connect: | No | Yes |
  And without:
  | does nothing without a connected bank account |

Skip (not finished below here)
 
   | Connect | connect | routingNumber | bankAccount | bankAccount2 | refills | target | achMin | saveWeekly |*
