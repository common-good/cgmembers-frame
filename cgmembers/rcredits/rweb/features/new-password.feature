Feature: A new password signs the account out elsewhere
AS a member
I WANT a new password to sign my account out on every other browser
SO someone who knew my old password loses access when I change it

Setup:
  Given members:
  | uid  | fullName | pass | email | flags  |*
  | .ZZA | Abe One  | a1   | a@    | member |
  And member is logged out

Scenario: A member changes password
  Given members:
  | uid  | fullName | pass | email | flags  |*
  | .ZZB | Bea Two  | b1   | b@    | member |
  And these "sessions":
  | uid  | sid    | ssid   |*
  | .ZZA | elseA  | elseA  |
  | .ZZB | elseB  | elseB  |
  When member ".ZZA" confirms form "settings/security/change-password" with values:
  | pass | pw        |*
  | a1   | Tq8-vRw2#nZp5Lk |
  Then no session "elseA"
  And these "sessions":
  | uid  | sid    |*
  | .ZZB | elseB  |

Scenario: A member resets password
  Given these "sessions":
  | uid  | sid    | ssid   |*
  | .ZZA | elseA  | elseA  |
  And next random code is "wHatEveR"
  When member "?" completes form "settings/password" with values:
  | qid           |*
  | a@example.com |
  And member "?" confirms form "reset/qid=NEWZZA&code=wHatEveR" with values:
  | pw       |*
  | Tq8-vRw2#nZp5Lk |
  Then member ".ZZA" is logged in
  And no session "elseA"

Scenario: A reset link sets the password of its own account only
  Given members:
  | uid  | fullName | pass | email | flags  |*
  | .ZZB | Bea Two  | b1   | b@    | member |
  And next random code is "wHatEveR"
  When member "?" completes form "settings/password" with values:
  | qid           |*
  | a@example.com |
  And member "?" confirms form "reset/qid=NEWZZA&code=wHatEveR" with values:
  | pw              | uid  |*
  | Tq8-vRw2#nZp5Lk | .ZZB |
  Then member ".ZZB" password is set to "b1"
  And member ".ZZA" password is set to "a1"
