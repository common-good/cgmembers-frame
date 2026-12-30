Feature: A user signs in to their Common Good account with multi-factor authentication
AS a member
I WANT to sign in to my Common Good account extra securely
SO I can view or change settings, view or handle past transactions, and/or pay or charge another account, without getting hacked

Setup:
  Given members:
  | uid  | fullName | pass | email | flags      |*
  | .ZZA | Abe One  | a1   | a@    | member,mfa |
  And member is logged out

Scenario: A member visits the member site
  When member "?" visits page "signin"
  Then we show "Welcome to %PROJECT" with:
  | Account ID | account ID or email |
  | Password   | Reset password |
  |~promo      | Not yet a member? |

Scenario: A member signs in with account ID on the member site with MFA
  Given next random code is "987654"
  And var "mfa" encrypts:
  | uid  | nonce     | expires    |*
  | .ZZA | %nextCode | %now+10min |
  When member "?" completes "signin" with:
  | qid  | pass |*
  | .ZZA | a1   |
  Then we redirect to "signin/mfa=%mfa"
  And we show "Confirm" with:
  | Passcode |
  | Trust this device |
  And member is logged out
  
  When member "?" completes "signin/mfa=%mfa" with:
  | uid  | mfa  | then | gotNonce | trust |*
  | .ZZA | %mfa |      | 987654   |       |
  Then member ".ZZA" is logged in
  And we redirect to "%CGPAY_URL"

Scenario: A member types the wrong nonce
  Given next random code is "987654"
  And var "mfa" encrypts:
  | uid  | nonce     | expires    |*
  | .ZZA | %nextCode | %now+10min |
  When member "?" completes "signin" with:
  | qid  | pass |*
  | .ZZA | a1   |
  And member "?" completes "signin/mfa=%mfa" with:
  | uid  | mfa  | then | gotNonce | trust |*
  | .ZZA | %mfa |      | 999999   |       |
  Then member is logged out
  And we say "error": "bad nonce"

Scenario: A member trusts this browser
  Given next random code is "987654"
  And var "mfa" encrypts:
  | uid  | nonce     | expires    |*
  | .ZZA | %nextCode | %now+10min |
  When member "?" completes "signin/mfa=%mfa" with:
  | uid  | mfa  | then | gotNonce | trust |*
  | .ZZA | %mfa |      | 987654   | 1     |
  Then member ".ZZA" is logged in
  And count "device_trust" is 1

  Given member is logged out
  When member "?" completes "signin" with:
  | qid  | pass |*
  | .ZZA | a1   |
  Then member ".ZZA" is logged in
  And we redirect to "%CGPAY_URL"

Scenario: A browser we did not give a key to is asked for the passcode
  Given cookie "trust-NEWZZA" is "1"
  And cookie "cgDevice" is "abc123"
  And next random code is "987654"
  And var "mfa" encrypts:
  | uid  | nonce     | expires    |*
  | .ZZA | %nextCode | %now+10min |
  When member "?" completes "signin" with:
  | qid  | pass |*
  | .ZZA | a1   |
  Then we redirect to "signin/mfa=%mfa"
  And member is logged out

Scenario: A member types the passcode too late
  Given var "mfa" encrypts:
  | uid  | nonce    | expires   |*
  | .ZZA | 987654   | %now-1min |
  When member "?" completes "signin/mfa=%mfa" with:
  | uid  | mfa  | then | gotNonce | trust |*
  | .ZZA | %mfa |      | 987654   |       |
  Then member is logged out
  And we say "error": "That passcode has expired. Please sign in again."

Scenario: Wrong passcodes count as failed sign-ins
  Given flood control is on
  And member ".ZZA" has 9 failed sign-ins
  And var "mfa" encrypts:
  | uid  | nonce    | expires    |*
  | .ZZA | 987654   | %now+10min |
  When member "?" completes "signin/mfa=%mfa" with:
  | uid  | mfa  | then | gotNonce | trust |*
  | .ZZA | %mfa |      | 999999   |       |
  Then we say "error": "bad nonce"

  Given flood control is on
  When member "?" completes "signin/mfa=%mfa" with:
  | uid  | mfa  | then | gotNonce | trust |*
  | .ZZA | %mfa |      | 987654   |       |
  Then member is logged out
  And we say "error": "There have been too many failed sign-in attempts to your account (%MAX_PW_FAILS). Try again later."

Scenario: A new password ends every browser's trust
  Given these "device_trust":
  | uid  | deviceHash | created |*
  | .ZZA | abc        | %now    |
  When member ".ZZA" completes "settings/security/change-password" with:
  | pass | pw              |*
  | a1   | Tq8-vRw2#nZp5Lk |
  Then count "device_trust" is 0
