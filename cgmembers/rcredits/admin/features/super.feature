
Feature: Super
AS a SuperAdministrator
I WANT to do super stuff that normal admins can't do
SO I can handle routine operations of the regional server, such as bank transfers and card-printing

Setup:
  Given members:
  | uid  | fullName | flags               |*
  | .ZZA | Abe One  | ok,confirmed,admin  |
  | .ZZB | Bea Two  | ok,confirmed        |
  | .ZZC | Cor Pub  | ok,confirmed,co     |
  
Scenario: An admin prints checks
  Given these "admins":
  | uid  | vKeyE     | can                             |*
  | .ZZA | DEV_VKEYE | v,seeDeposits,printChecks,panel |
  And these "txs2":
  | xid  | payee | amount | deposit    |*
  | 3    | .ZZB  | 123    | %yesterday |
  And member ".ZZA" is signed in

  When member ".ZZA" scans admin card "DEV_VKEYPW"
  Then cryptcookie "vKeyPw" decrypted is "DEV_VKEYPW"

  When member ".ZZA" visits "sadmin/checks/way=In&date=%yesterday"
  Then we show PDF with:
  | Bea Two | 123.00 | for %PROJECT credit |

  Given member ".ZZB" is signed in
  When member ".ZZB" scans admin card "DEV_VKEYPW"
  Then we say "error": "no page permission" with:
  | page | Panel |**

Scenario: A member tries to do an admin thing
  When member ".ZZB" visits "sadmin/checks/way=In&date=%yesterday"
  Then we say "error": "no page permission" with:
  | page | Checks |**

Scenario: An admin tries to do an admin thing with insufficient permissions
  When member ".ZZA" visits "sadmin/checks/way=In&date=%yesterday"
  Then we say "error": "no page permission" with:
  | page | Checks |**

Scenario: A superAdmin grants super permission to another admin

Scenario: The PHP window is only for local machines and one account on beta
  Given members:
  | uid  | fullName  | flags              |*
  | .AAA | Wil Tech  | ok,confirmed,admin |
  And these "admins":
  | uid  | vKeyE     | can  |*
  | .ZZA | DEV_VKEYE | code |
  | .AAA | DEV_VKEYE | code |
  Then the PHP window is open to:
  | who    | agent | local | beta | main | test | dev | staging | demo |*
  | .AAA   |       | yes   | yes  | no   | no   | no  | no      | no   |
  | .ZZA   |       | yes   | no   | no   | no   | no  | no      | no   |
  | .ZZB   |       | yes   | no   | no   | no   | no  | no      | no   |
  | .AAA   | .ZZA  | yes   | no   | no   | no   | no  | no      | no   |
  | super  |       | yes   | no   | no   | no   | no  | no      | no   |
  | nobody |       | yes   | no   | no   | no   | no  | no      | no   |

Scenario: The account with the PHP window on beta loses it with its code permission
  Given members:
  | uid  | fullName  | flags              |*
  | .AAA | Wil Tech  | ok,confirmed,admin |
  Then the PHP window is open to:
  | who  | agent | local | beta |*
  | .AAA |       | yes   | no   |

Scenario: An administrator password must score higher than a member's
  Then these passwords are strong enough for an admin:
  | pw                           | avoid  | ok  |*
  | k                            |        | no  |
  | abcdefghijk                  |        | no  |
  | zzzzzzzzzzzzzzz1             |        | no  |
  | Password1234!                |        | no  |
  | qwertyuiop12                 |        | no  |
  | aB3$efghi                    |        | no  |
  | aB3$efghij                   |        | yes |
  | aB3[efghij                   |        | yes |
  | aB3$efghij                   | efghij | no  |
  | tnmkrhzjwpqlxyuP1           |        | yes |
  | correct horse battery staple |        | yes |
