Feature: Admin pages
AS an administrator
I WANT the admin pages to offer only what works and only what is safe here
SO I do not waste time or lose data

Setup:
  Given members:
  | uid  | fullName | flags              | activated | notes   |*
  | .ZZA | Abe One  | ok,confirmed,admin | %today-2y |         |
  | .ZZB | Bea Two  | ok,confirmed       | %today-1y |         |
  | .ZZC | Citre    | co                 |         0 | old ZAP |
  And these "admins":
  | uid  | vKeyE     | can                                                      |*
  | .ZZA | DEV_VKEYE | region,panel,followup,printCards,deleteAcct,code,seeAccts |
  And member ".ZZB" has "card" steps done: "all"

# Rule: test data can be removed only on a developer's own machine, so no other server offers to

Scenario: An admin looks at the Handy menu on a developer's machine
  When member ".ZZA" visits "sadmin/handy"
  Then we show "Handy Links" with:
  | REMOVE test data      |
  | Clear Cache           |

Scenario: An admin looks at the Handy menu on an online server
  Given this server is online
  When member ".ZZA" visits "sadmin/handy"
  Then we show "Handy Links" with:
  | Clear Cache           |
  And without:
  | REMOVE test data      |

# Rule: the Admin Action Page lists everyone who needs attention, including members waiting for a card

Scenario: An admin looks at the Admin Action Page
  When member ".ZZA" visits "sadmin/followup"
  Then we show "Admin Action Page" with:
  | DELETE      | Citre   |
  And with:
  | no card yet | Bea Two |
  And without:
  | Print Cards |
