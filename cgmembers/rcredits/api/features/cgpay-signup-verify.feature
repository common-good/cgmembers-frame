Feature: CGPay signup-verify
AS the node cgpay app
I WANT PHP to complete signup when I pass a verified email code and a strong password
SO a new member can set their password and be signed in on this device.

Setup:
  Given members:
  | uid  | fullName | email | phone        | flags |*
  | .ZPD | Dee Four | d@    | +14135550104 |       |
  And member ".ZPD" has "person" steps done: "signup"
  And member ".ZPD" one-time password is "SignupCode-ZPD-32"

# Rule: a new account (not yet approved) completes signup with the emailed code

Scenario: The node app completes signup for a new account
  When cgpay posts "signup-verify" with:
  | uid  | code              | newPassword     |*
  | .ZPD | SignupCode-ZPD-32 | Str0ng!Passw0rd |
  Then we reply "ok"
  And members have:
  | uid  | flags | signed | signedBy |*
  | .ZPD |       | %now   | Dee Four |
  And member ".ZPD" has "person" steps done: "signup agree verifyemail"
  And member ".ZPD" steps left "verifyid photo contact preferences donate fund"

# Rule: a weak password is refused and the code stays usable, so the member can try another

Scenario: The node app completes signup with a weak password
  When cgpay posts "signup-verify" with:
  | uid  | code              | newPassword |*
  | .ZPD | SignupCode-ZPD-32 | newpass99   |
  Then we reply "syntax" with field error "newPassword": "weak pass"
  And member ".ZPD" one-time password is "SignupCode-ZPD-32"

# Rule: too many wrong codes block the account for a while, even with the right code

Scenario: The node app completes signup after too many wrong codes
  Given flood control is on
  And member ".ZPD" has 10 failed sign-ins
  When cgpay posts "signup-verify" with:
  | uid  | code              | newPassword     |*
  | .ZPD | SignupCode-ZPD-32 | Str0ng!Passw0rd |
  Then we reply "toomany"
  And members have:
  | uid  | signed |*
  | .ZPD |      0 |
