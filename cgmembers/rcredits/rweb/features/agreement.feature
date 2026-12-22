Feature: Agreement and email check during setup
AS a new member
I WANT to agree to the Common Good Agreement and prove my email address
SO my account can be activated

Setup:
  Given members:
  | uid  | fullName | email | flags        |*
  | .ZZA | Abe One  | a@    | ok,confirmed |
  | .ZZB | Bea Two  | b@    | confirmed    |
  And member ".ZZB" has "person" steps done: "signup"

Scenario: A member signs the agreement on PHP's page
  Given the node app is off
  When member ".ZZB" completes form "community/agreement" with values:
  | signedBy |**
  Then members have:
  | uid  | signed | signedBy |*
  | .ZZB | %today | Bea Two  |
  And member ".ZZB" steps left "verifyid contact preferences donate fund verifyemail"

Scenario: A member with a verified email address visits the resend page
  Given the node app is off
  When member ".ZZA" visits page "settings/resend"
  Then we show "Resend Verification Email"
