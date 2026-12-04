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
  | uid  | code              | newPassword     | agreementAccepted |*
  | .ZPD | SignupCode-ZPD-32 | Tr0ub4dor&3xyz! | 1                 |
  Then we reply "ok" with JSON values:
  | next              |*1
  | settings/verifyid |
  And members have:
  | uid  | signed | signedBy |*
  | .ZPD | %now   | Dee Four |
  And member ".ZPD" has "person" steps done: "signup agree verifyemail"
  And member ".ZPD" steps left "verifyid photo contact preferences donate fund"

# Rule: a company described before the person's account (company first) is made now, with the person as its manager, and its steps come first

Scenario: The node app completes signup for a person who described their company first
  Given member ".ZPD" described a company first:
  | fullName     | legalName    | federalId | founded      | zip   | phone        | email          | selling | sellCG | coType  |*
  | Jan's Bakery | Jan's Bakery | 043849283 | %daystart-3y | 01004 | +14132530004 | jb@example.com | bread   | 1      | %CO_LLC |
  When cgpay posts "signup-verify" with:
  | uid  | code              | newPassword     | agreementAccepted |*
  | .ZPD | SignupCode-ZPD-32 | Tr0ub4dor&3xyz! | 1                 |
  Then we reply "ok" with JSON values:
  | next          |*1
  | settings/fund |
  And members:
  | uid  | fullName     | federalId | zip   | email          | selling | coType | helper | flags        |*
  | .AAA | Jan's Bakery | 043849283 | 01004 | jb@example.com | bread   | %CO_LLC | .ZPD   | co,confirmed |
  And these "u_relations":
  | main | other | permission | otherNum |*
  | .AAA | .ZPD  | manage     | 1        |
  And member ".AAA" steps left "fund contact backing photo donate company crumbs verifyemail"
  And member ".ZPD" steps left "verifyid photo contact preferences donate fund"

# Rule: the member accepts the Agreement when setting the password, unless they accepted it at signup (the older signup page)

Scenario: The node app completes signup without the Agreement
  When cgpay posts "signup-verify" with:
  | uid  | code              | newPassword     |*
  | .ZPD | SignupCode-ZPD-32 | Tr0ub4dor&3xyz! |
  Then we reply "syntax" with field error "agreementAccepted": "You must agree to the Common Good Agreement to continue."
  And member ".ZPD" one-time password is "SignupCode-ZPD-32"

Scenario: The node app completes signup for a member who accepted the Agreement at signup
  Given member ".ZPD" has "person" steps done: "signup agree"
  When cgpay posts "signup-verify" with:
  | uid  | code              | newPassword     |*
  | .ZPD | SignupCode-ZPD-32 | Tr0ub4dor&3xyz! |
  Then we reply "ok"
  And members have:
  | uid  | signed | signedBy |*
  | .ZPD | %now   | Dee Four |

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
  | .ZPD | SignupCode-ZPD-32 | Tr0ub4dor&3xyz! |
  Then we reply "toomany"
  And members have:
  | uid  | signed |*
  | .ZPD |      0 |
