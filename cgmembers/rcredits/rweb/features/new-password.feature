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
  | .ZZC | Coco Co  |      | c@    | member,co |
  And these "sessions":
  | uid  | sid    | ssid   |*
  | .ZZA | elseA  | elseA  |
  | .ZZB | elseB  | elseB  |
  And these "app_tokens":
  | uid  | tokenHash | created | lastUsed | expires |*
  | .ZZA | own       | %now    | %now     | %now+1d |
  | .ZZB | other     | %now    | %now     | %now+1d |
  And these "app_tokens":
  | uid  | tokenHash | created | lastUsed | expires | lockedTo |*
  | .ZZA | register  | %now    | %now     | %now+1d | .ZZC     |
  When member ".ZZA" confirms form "settings/security/change-password" with values:
  | pass | pw        |*
  | a1   | Tq8-vRw2#nZp5Lk |
  Then no session "elseA"
  And these "sessions":
  | uid  | sid    |*
  | .ZZB | elseB  |
  And these "app_tokens":
  | uid  | tokenHash | revoked |*
  | .ZZA | own       | %now    |
  | .ZZA | register  |         |
  | .ZZB | other     |         |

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
