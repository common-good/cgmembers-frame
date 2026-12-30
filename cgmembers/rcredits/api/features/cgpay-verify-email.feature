Feature: CGPay verify email
AS a member whose email check is still to do
I WANT the link sent again, to a corrected address if I give one
SO I can finish setting up my account

Setup:
  Given members:
  | uid  | fullName | email | flags        |*
  | .ZPA | Abe One  | a@    | ok,confirmed |
  | .ZPB | Bea Two  | b@    | confirmed    |
  | .ZPC | Coco Co  | c@    | confirmed,co |
  And these "u_relations":
  | main | agent | num | permission |*
  | .ZPC | .ZPA  |   1 | manage     |
  And member ".ZPB" has "person" steps done: "signup agree"
  And member ".ZPC" has "co" steps done: "signup fund contact donate company"
  And member ".ZPA" has a live-site session for ".ZPA" kept as var "sessA"
  And member ".ZPA" has a live-site session for ".ZPC" kept as var "mgrC"
  And member ".ZPB" has a live-site session for ".ZPB" kept as var "bea"

# Rule: the link goes to a good address that is free to use, and only while the email check is left

Scenario: A company has the link sent again to a corrected address
  When cgpay posts "verify-email" with:
  | ssid  | email |*
  | %mgrC | A@    |
  Then we reply "ok" with JSON values:
  | email |*1
  | ?     |
  And members have:
  | uid  | email |*
  | .ZPC | a@    |
  And we email "verify-co" to member "a@" with subs:
  | fullName | qid      | site      | code | pwMsg      |*
  | Coco Co  | NEWZPC-A | %BASE_URL | ?    | co nonpass |

Scenario: A member gives an address someone else uses
  When cgpay posts "verify-email" with:
  | ssid | email |*
  | %bea | a@    |
  Then we reply "syntax" with field error "email": "Someone is already using that email address (maybe you!)."
  And members have:
  | uid  | email |*
  | .ZPB | b@    |
  And no email has "verify"

Scenario: The address is not an address
  When cgpay posts "verify-email" with:
  | ssid | email |*
  | %bea | nope  |
  Then we reply "syntax" with field error "email": "That email address is not valid."

Scenario: A member with no email check left asks
  When cgpay posts "verify-email" with:
  | ssid   | email |*
  | %sessA | d@    |
  Then we reply "syntax" with field error "form": "There is no email check left to do for this account."
  And members have:
  | uid  | email |*
  | .ZPA | a@    |
