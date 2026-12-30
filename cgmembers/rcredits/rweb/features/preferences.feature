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
  And radio "statements" is "decline to make a donation"
  And radio "secretBal" is "No"
  And radio "nosearch" is "Yes"
  And without:
  | Food Fund |  |

Scenario: A member finds the link to close the account on the preferences page
  Given the node app is off
  When member ".ZZA" visits page "settings/preferences"
  Then we show "Account Preferences" with:
  | Close this account |
  When member ".ZZA" visits page "settings/close"
  Then we show "Unsubscribe"

Scenario: A member closes the account on the node app
  When member ".ZZA" visits page "settings/close"
  Then we redirect to "%CGPAY_URL/close-account"

Scenario: A new member sees no link to close the account during setup
  Given the node app is off
  And member ".ZZA" has "person" steps done: "signup agree verifyid contact"
  When member ".ZZA" visits page "settings/preferences"
  Then we show "Account Preferences"
  And without:
  | Close this account |

Scenario: A company agent visits the preferences page
  Given the node app is off
  And member ".ZZC" has "co" steps done: "signup preferences"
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

# Rule: A member who has not chosen how to get statements must choose

Scenario: A new member must choose before saving, and then sees that choice
  Given the node app is off
  And members have:
  | uid  | flags        |*
  | .ZZA | ok,confirmed |
  And member ".ZZA" has "person" steps done: "signup agree verifyid contact"
  When member ".ZZA" visits page "settings/preferences"
  Then radio "statements" is ""
  And radio "secretBal" is "No"

  When member ".ZZA" completes form "settings/preferences" with values:
  | roundup | nosearch | secretBal | snap |*
  |       1 |        0 |         0 |    0 |
  Then we say "error": "choose statements"
  And members:
  | uid  | flags        |*
  | .ZZA | ok,confirmed |

  When member ".ZZA" completes form "settings/preferences" with values:
  | roundup | statements | nosearch | secretBal | snap |*
  |       1 | electronic |        0 |         0 |    0 |
  Then members:
  | uid  | flags                |*
  | .ZZA | ok,confirmed,roundup |

  When member ".ZZA" visits page "settings/preferences"
  Then radio "statements" is "accept electronic"

# Rule: A member who wants printed statements donates the monthly cost or declines to

Scenario: A member donates the cost of printed statements
  Given the node app is off
  And balances:
  | uid  | balance |*
  | .ZZA |     100 |
  When member ".ZZA" completes form "settings/preferences" with values:
  | roundup | statements | nosearch | secretBal | snap |*
  |       0 | donate     |        0 |         0 |    0 |
  Then members:
  | uid  | flags                          |*
  | .ZZA | ok,member,confirmed,ided,paper |
  And these "tx_timed":
  | id | action | start | from | to  | amount             | period | purpose         | flags | end  |*
  |  1 | pay    | %now  | .ZZA | cgf | %R_STATEMENT_COST  | month  | %STATEMENT_GIFT | gift  | %NUL |
  And these "txs":
  | xid | created | amount            | payer | payee    | purpose         | recursId | flags    |*
  |   1 | %today  | %R_STATEMENT_COST | .ZZA  | regulars | %STATEMENT_GIFT |        1 | gift,thx |
  And we say "status": "gift thanks|cggift thanks" with subs:
  | coName | %PROJECT |**

  When member ".ZZA" visits page "settings/preferences"
  Then radio "statements" is "will donate $%R_STATEMENT_COST per month"

  When member ".ZZA" completes form "settings/preferences" with values:
  | roundup | statements | nosearch | secretBal | snap |*
  |       0 | donate     |        0 |         0 |    0 |
  Then count "tx_timed" is 1
  And count "txs" is 1

Scenario: A member gets printed statements at no charge, which ends the donation for them but not another gift
  Given the node app is off
  And these "tx_timed":
  | id | action | start     | from | to  | amount | period | purpose         | flags |*
  |  1 | pay    | %today-1d | .ZZA | cgf |     10 | month  | %STATEMENT_GIFT | gift  |
  |  2 | pay    | %today-1d | .ZZA | cgf |     50 | year   | donation        | gift  |
  When member ".ZZA" completes form "settings/preferences" with values:
  | roundup | statements | nosearch | secretBal | snap |*
  |       0 | free       |        0 |         0 |    0 |
  Then we say "status": "statement gift ended"
  And members:
  | uid  | flags                          |*
  | .ZZA | ok,member,confirmed,ided,paper |
  And these "tx_timed":
  | id | amount | purpose         | end  |*
  |  1 |     10 | %STATEMENT_GIFT | %now |
  |  2 |     50 | donation        | %NUL |
  And count "txs" is 0

  When member ".ZZA" visits page "settings/preferences"
  Then radio "statements" is "decline to make a donation"

Scenario: A member goes back to electronic statements, which ends the donation for printed ones
  Given the node app is off
  And these "tx_timed":
  | id | action | start     | from | to  | amount | period | purpose         | flags |*
  |  1 | pay    | %today-1d | .ZZA | cgf |     10 | month  | %STATEMENT_GIFT | gift  |
  When member ".ZZA" completes form "settings/preferences" with values:
  | roundup | statements | nosearch | secretBal | snap |*
  |       0 | electronic |        0 |         0 |    0 |
  Then we say "status": "statement gift ended"
  And members:
  | uid  | flags                    |*
  | .ZZA | ok,member,confirmed,ided |
  And these "tx_timed":
  | id | purpose         | end  |*
  |  1 | %STATEMENT_GIFT | %now |
