Feature: Preferences
AS a member
I WANT to set certain preferences
SO I can automate and control the behavior of my rCredits account.

Setup:
  Given members:
  | uid  | crumbs | minimum | savingsAdd | saveWeekly | achMin | backing | floor | flags   |*
  | .ZZA |    .01 |     100 |          0 |          1 |     20 |     100 |    10 | ok,confirmed,nosearch,paper |
  | .ZZC |    .02 |     -10 |         10 |          0 |     50 |      10 |     0 | ok,co,confirmed,secret |
  And these "relations":
  | reid | main | other | permission |*
  |    1 | .ZZC | .ZZA  | manage     |
  
Scenario: A member visits the preferences page where the node app has it
  When member ".ZZA" visits page "settings/preferences"
  Then we redirect to "%CGPAY_URL/settings/preferences"

Scenario: A member visits the preferences page
  Given the node app is off
  When member ".ZZA" visits page "settings/preferences"
  Then we show "Account Preferences" with:
  | Round Up         |  |
  | Food Assistance? |  |
  And radio "statements" is "printed statements"
  And radio "secretBal" is "No"
  And radio "nosearch" is "Yes"
  And without:
  | Food Fund |  |

Scenario: A company agent visits the preferences page
  Given the node app is off
  When member "C:A" visits page "settings/preferences"
  Then we show "Account Preferences" with:
  | Statements |     |
  And without:
  | Food Assistance? |  |  
  And radio "statements" is "accept electronic"
  And radio "secretBal" is "Yes"

Scenario: A company agent saves preferences where the node app is off
  Given the node app is off
  When member "C:A" completes form "settings/preferences" with values:
  | statements | secretBal | debtOk | balFirst |*
  | electronic |         0 |      0 |        1 |
  Then members:
  | uid  | flags                 |*
  | .ZZC | ok,member,confirmed,ided,co,balFirst |

Scenario: A member changes preferences
  Given the node app is off
  And these "txs": 
  | xid | created   | amount | payer | payee | purpose |*
  |   3 | %today-1m |    250 | ctty | .ZZA | grant   |
  And member ".ZZA" has no photo ID recorded
  When member ".ZZA" completes form "settings/preferences" with values:
  | roundup | statements | nosearch | secretBal | snap |*
  |       1 | electronic |        0 |         1 |    1 |
  Then members:
  | uid  | snap | flags   |*
  | .ZZA |    1 | ok,member,confirmed,secret,roundup |

Scenario: A new member does the preferences step where the node app is off
  Given the node app is off
  And member ".ZZA" has "person" steps done: "signup agree verifyid photo contact"
  When member ".ZZA" completes form "settings/preferences" with values:
  | roundup | statements | nosearch | secretBal | snap |*
  |       0 | electronic |        0 |         0 |    0 |
  Then we redirect to "community/donate"
  And member ".ZZA" steps left "donate fund verifyemail"
