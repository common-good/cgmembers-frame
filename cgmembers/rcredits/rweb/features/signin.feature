Feature: A user signs in to their Common Good account
AS a member
I WANT to sign in to my Common Good account
SO I can view or change settings, view or handle past transactions, and/or pay or charge another account

Setup:
  Given members:
  | uid  | fullName | pass | email | flags  |*
  | .ZZA | Abe One  | a1   | a@    | member |
  And member is logged out

Scenario: A member visits the member site
  When member "?" visits page "signin"
  Then we show "Welcome to %PROJECT" with:
  | Account ID | account ID or email |
  | Password   | Reset password |
  |~promo      | Not yet a member? |

Scenario: A member signs in with account ID on the member site
  When member "?" confirms form "signin" with values:
  | qid  | pass |*
  | .ZZA | a1   |
  Then member ".ZZA" is logged in
  And we redirect to "%CGPAY_URL"
  #And we show "You: Abe One"

Scenario: A member signs in with email on the member site
  When member "?" confirms form "signin" with values:
  | qid           | pass |*
  | a@example.com | a1   |
  Then member ".ZZA" is logged in
  And we redirect to "%CGPAY_URL"
  #And we show "You: Abe One"

Scenario: A member with an accented name signs in by full name, typed without the accents
  # mb_chr(233) is an e with an acute accent, mb_chr(241) an n with a tilde
  Given members:
  | uid  | fullName                                            | pass | email | flags  |*
  | .ZZB | %("Jos" . mb_chr(233) . " Mu" . mb_chr(241) . "oz") | b1   | b@    | member |
  When member "?" confirms form "signin" with values:
  | qid        | pass |*
  | Jose Munoz | b1   |
  Then member ".ZZB" is logged in

Scenario: A member whose short name dropped its accented letters signs in by full name
  # accounts made before short names kept accents have names like this
  Given members:
  | uid  | fullName                                            | pass | email | flags  |*
  | .ZZB | %("Jos" . mb_chr(233) . " Mu" . mb_chr(241) . "oz") | b1   | b@    | member |
  And members have:
  | uid  | name    |*
  | .ZZB | josmuoz |
  When member "?" confirms form "signin" with values:
  | qid                                                 | pass |*
  | %("Jos" . mb_chr(233) . " Mu" . mb_chr(241) . "oz") | b1   |
  Then member ".ZZB" is logged in

Scenario: A member types the wrong password
  When member "?" confirms form "signin" with values:
  | qid    | pass |*
  | .ZZA   | a2   |
  Then we say "error": "bad login"

Scenario: The administrator types the wrong password
  Given members have:
  | uid | pass |*
  | 1   | a1   |
  When member "?" confirms form "signin" with values:
  | qid   | pass |*
  | admin | a2   |
  Then we say "error": "bad login"
  And member is logged out

Scenario: A member types an unknown username/ID
  When member "?" confirms form "signin" with values:
  | qid   | pass |*
  | bogus | a1   |
  Then we say "error": "bad login"

# Rule: Too many failed sign-ins block the account (from that address), and too many from one address block it for every account.

Scenario: A member whose account had too many failed sign-ins is blocked
  Given flood control is on
  And member ".ZZA" has 10 failed sign-ins
  When member "?" confirms form "signin" with values:
  | qid  | pass |*
  | .ZZA | a1   |
  Then we say "error": "There have been too many failed sign-in attempts to your account (%MAX_PW_FAILS). Try again later."

Scenario: An address with too many failed sign-ins is blocked even for an unknown account
  Given flood control is on
  And member "" has 50 failed sign-ins
  When member "?" confirms form "signin" with values:
  | qid   | pass |*
  | bogus | a1   |
  Then we say "error": "There have been too many failed sign-in attempts from your IP Address. Try again later."

Scenario: A member whose password has an older kind of hash signs in
  Given member ".ZZA" has an old-style hash of password "a1"
  And these "app_tokens":
  | uid  | tokenHash | created | lastUsed | expires |*
  | .ZZA | abc       | %now    | %now     | %now+1d |
  When member "?" confirms form "signin" with values:
  | qid  | pass |*
  | .ZZA | a1   |
  Then member ".ZZA" is logged in
  And member ".ZZA" password hash is "argon2id"
  And count "app_tokens" is 1
  And these "app_tokens":
  | uid  | tokenHash | revoked |*
  | .ZZA | abc       |         |

Scenario: A member with an older kind of hash types the wrong password
  Given member ".ZZA" has an old-style hash of password "a1"
  When member "?" confirms form "signin" with values:
  | qid  | pass |*
  | .ZZA | a2   |
  Then member is logged out
  And member ".ZZA" password hash is "$S$"

#.........................................................

Scenario: A member asks for a new password for username
  Given next random code is "wHatEveR"
  When member "?" completes form "settings/password" with values:
  | qid    |*
  | .ZZA   |
  Then we email "password-reset" to member "a@example.com" with subs:
  | fullName | site      | qid    | code     |*
  | Abe One  | %BASE_URL | .ZZA   | wHatEveR |
  
Scenario: A member asks for a new password for account ID
  Given next random code is "wHatEveR"
  When member "?" completes form "settings/password" with values:
  | qid     |*
  | newzza |
  Then we email "password-reset" to member "a@example.com" with subs:
  | fullName | site      | qid    | code     |*
  | Abe One  | %BASE_URL | .ZZA   | wHatEveR |
  
Scenario: A member asks for a new password for email
  Given next random code is "wHatEveR"
  When member "?" completes form "settings/password" with values:
  | qid           |*
  | a@example.com |
  Then we email "password-reset" to member "a@example.com" with subs:
  | fullName | site      | qid    | code     |*
  | Abe One  | %BASE_URL | .ZZA   | wHatEveR |

Scenario: A member asks for a new password for an unknown account
  When member "?" completes form "settings/password" with values:
  | qid   |*
  | bogus |
  Then we say "error": "bad account id"

Scenario: A member asks for a new password for a company
  Given members:
  | uid  | fullName | pass | email | flags |*
  | .ZZC | Our Pub  | c1   | c@    | co    |
  When member "?" completes form "settings/password" with values:
  | qid    |*
  | newzzc |
  Then we say "error": "no co pass" with subs:
  | company |*
  | Our Pub |

#.........................................................

Scenario: A member clicks a link to reset password
  Given next random code is "wHatEveR"
  When member "?" completes form "settings/password" with values:
  | qid           |*
  | a@example.com |
  And member "?" visits page "reset/qid=NEWZZA&code=wHatEveR"
  Then we show "Choose a New Password"

  When member "?" confirms form "reset/qid=NEWZZA&code=wHatEveR" with values:
  | pw              |*
  | Tq8-vRw2#nZp5Lk |
  Then member ".ZZA" is logged in
  And we redirect to "%CGPAY_URL"
  #And we show "You: Abe One"

  Given member is logged out
  When member "?" confirms form "signin" with values:
  | qid    | pass            |*
  | .ZZA   | Tq8-vRw2#nZp5Lk |
  Then we redirect to "%CGPAY_URL"
  #Then we show "You: Abe One"
  And member ".ZZA" is logged in

Scenario: A member tries to reset a password to a weak one
  Given next random code is "wHatEveR"
  And member "?" completes form "settings/password" with values:
  | qid           |*
  | a@example.com |
  When member "?" confirms form "reset/qid=NEWZZA&code=wHatEveR" with values:
  | pw       |*
  | Passw0rd!|
  Then we say "error": "weak pass"

Scenario: A member clicks a link to reset password with wrong code
  Given next random code is "wHatEveR"
  And member "?" completes form "settings/password" with values:
  | qid           |*
  | a@example.com |
  When member "?" visits page "reset/qid=NEWZZA&code=NOTwHatEveR"
  Then we say "error": "bad login"

Scenario: A member clicks a link to reset password for unknown account
  Given next random code is "wHatEveR"
  And member "?" completes form "settings/password" with values:
  | qid           |*
  | a@example.com |
  When member "?" visits page "reset/qid=NEWZZA&code=NOTwHatEveR"
  Then we say "error": "bad login"
