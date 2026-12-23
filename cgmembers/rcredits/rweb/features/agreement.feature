Feature: Agreement and email check during setup
AS a new member
I WANT to agree to the Common Good Agreement and prove my email address
SO my account can be activated

Setup:
  Given members:
  | uid  | fullName | email | flags           |*
  | .ZZA | Abe One  | a@    | ok,confirmed    |
  | .ZZB | Bea Two  | b@    | confirmed       |
  | .ZZC | Our Pub  | c@    | confirmed,co    |
  And these "u_relations":
  | main | other | permission | otherNum |*
  | .ZZC | .ZZA  | manage     | 1        |
  And member ".ZZB" has "person" steps done: "signup"
  And member ".ZZC" has "co" steps done: "signup fund contact donate company"

# Rule: a member who has not signed the agreement does so once, on the node app when there is one

Scenario: The agreement step is on the node app
  When member ".ZZB" visits page "community/agreement"
  Then we redirect offsite to "/community/agreement"

Scenario: The node app's agreement step links to the text
  When member ".ZZB" visits page "community/agreement/read=1"
  Then we show "Common Good Agreement"

Scenario: A member who already agreed reads the agreement
  When member ".ZZA" visits page "community/agreement"
  Then we show "Common Good Agreement"

Scenario: A member signs the agreement on PHP's page
  Given the node app is off
  When member ".ZZB" completes form "community/agreement" with values:
  | signedBy |**
  Then members have:
  | uid  | signed | signedBy |*
  | .ZZB | %today | Bea Two  |
  And member ".ZZB" steps left "verifyid contact preferences donate fund verifyemail"

# Rule: the link that proves an email address can be sent again only while that step is left

Scenario: The email check step is on the node app
  When member "C:A" visits page "settings/verifyemail"
  Then we redirect offsite to "/settings/verifyemail"
  When member "C:A" visits page "settings/resend"
  Then we redirect offsite to "/settings/verifyemail"

Scenario: A company corrects its address on PHP's page
  Given the node app is off
  When member "C:A" completes form "settings/resend" with values:
  | email |*
  | d@    |
  Then members have:
  | uid  | email |*
  | .ZZC | d@    |
  And we say "status": "Email sent"

Scenario: A member with no email check left goes to the contact page
  Given the node app is off
  When member ".ZZA" visits page "settings/resend"
  Then we show "Contact Information"
