Feature: CGPay company signup
AS a member or visitor using node's company form
I WANT PHP to check the form and make the company as its own form does
SO my company has an account that I manage

Setup:
  Given members:
  | uid  | fullName | phone  | email | cc  | flags           | city | state | balance | floor |*
  | .ZPA | Abe One  | +20001 | a@    | ccA | ok,confirmed    | Aton | AL    | 100     | 0     |
  | .ZPC | Coco Co  | +20003 | c@    | ccC | ok,confirmed,co | Cton | CA    | 100     | 0     |
  And these "u_relations":
  | main | agent | num | permission |*
  | .ZPC | .ZPA  |   1 | manage     |
  And member ".ZPA" has a live-site session for ".ZPA" kept as var "sessA"

# Rule: a signed-in member's company is made at once, managed by them

Scenario: A member opens a company account
  When cgpay posts "signup-co" with:
  | ssid   | coType | fullName | email | zip   | phone        | selling | sellCG | founded    | federalId  | agreementAccepted |*
  | %sessA | 3      | New Co   | d@    | 01004 | 413-253-0004 | Fish    | 1      | 2020-01-15 | 04-3849283 | 1                 |
  Then we reply "ok" with JSON values:
  | url |*1
  | ?   |
  And members:
  | uid  | fullName | legalName | email | phone        | zip   | federalId | flags        | helper | coType | selling | signedBy |*
  | .AAA | New Co   | New Co    | d@    | +14132530004 | 01004 | 043849283 | confirmed,co | .ZPA   | LLC    | fish    | Abe One  |
  And these "u_relations":
  | main | agent | num | permission |*
  | .AAA | .ZPA  |   1 | manage     |

Scenario: A member acting for a company opens another, which the member manages
  Given member ".ZPA" has a live-site session for ".ZPC" kept as var "mgrC"
  When cgpay posts "signup-co" with:
  | ssid   | coType | fullName | email | zip   | phone        | selling | sellCG | founded    | federalId  | agreementAccepted |*
  | %mgrC  | 3      | New Co   | d@    | 01004 | 413-253-0004 | Fish    | 0      | 2020-01-15 | 04-3849283 | 1                 |
  Then we reply "ok" with JSON values:
  | url |*1
  | ?   |
  And these "u_relations":
  | main | agent | num | permission |*
  | .AAA | .ZPA  |   1 | manage     |

Scenario: A member gives the company a legal name with odd spacing
  When cgpay posts "signup-co" with:
  | ssid   | coType | fullName | legalName       | email | zip   | phone        | selling | sellCG | founded    | federalId  | agreementAccepted |*
  | %sessA | 3      | New Co   | New  Co Limited | d@    | 01004 | 413-253-0004 | Fish    | 1      | 2020-01-15 | 04-3849283 | 1                 |
  Then we reply "ok" with JSON values:
  | url |*1
  | ?   |
  And members:
  | uid  | fullName | legalName      |*
  | .AAA | New Co   | New Co Limited |

# Rule: the company's email check is skipped only when the address is the manager's own, already verified one

Scenario: A member gives the company their own verified email address
  Given member ".ZPA" has "person" steps done: "signup verifyemail"
  When cgpay posts "signup-co" with:
  | ssid   | coType | fullName | email | zip   | phone        | selling | sellCG | founded    | federalId  | agreementAccepted |*
  | %sessA | 3      | New Co   | A@    | 01004 | 413-253-0004 | Fish    | 1      | 2020-01-15 | 04-3849283 | 1                 |
  Then we reply "ok" with JSON values:
  | url |*1
  | ?   |
  And member ".AAA" steps left "fund contact donate company"
  And no email has "verify-co"

Scenario: A member gives the company another email address
  Given member ".ZPA" has "person" steps done: "signup verifyemail"
  When cgpay posts "signup-co" with:
  | ssid   | coType | fullName | email | zip   | phone        | selling | sellCG | founded    | federalId  | agreementAccepted |*
  | %sessA | 3      | New Co   | d@    | 01004 | 413-253-0004 | Fish    | 1      | 2020-01-15 | 04-3849283 | 1                 |
  Then we reply "ok" with JSON values:
  | url |*1
  | ?   |
  And member ".AAA" steps left "fund contact donate company verifyemail"
  And we email "verify-co" to member "d@" with subs:
  | fullName | qid    | site      | code | pwMsg      |*
  | New Co   | NEWAAA | %BASE_URL | ?    | co nonpass |

Scenario: A member whose own email address is not verified gives it to the company
  Given member ".ZPA" has "person" steps done: "signup"
  When cgpay posts "signup-co" with:
  | ssid   | coType | fullName | email | zip   | phone        | selling | sellCG | founded    | federalId  | agreementAccepted |*
  | %sessA | 3      | New Co   | a@    | 01004 | 413-253-0004 | Fish    | 1      | 2020-01-15 | 04-3849283 | 1                 |
  Then we reply "ok" with JSON values:
  | url |*1
  | ?   |
  And member ".AAA" steps left "fund contact donate company verifyemail"
  And we email "verify-co" to member "a@" with subs:
  | fullName | qid    | site      | code | pwMsg      |*
  | New Co   | NEWAAA | %BASE_URL | ?    | co nonpass |

# Rule: an administrator who may help with signup opens a company account for a member, who then manages it

Scenario: An administrator opens a company account for a member
  Given members:
  | uid  | fullName | email | flags        |*
  | .ZPD | Dee Four | dd@   | ok,confirmed |
  And members have:
  | uid  | flags              |*
  | .ZPA | ok,confirmed,admin |
  And these "admins":
  | uid  | vKeyE     | can                               |*
  | .ZPA | DEV_VKEYE | v,seeAccts,manageAccts,helpSignup |
  And member ".ZPA" has a live-site session for ".ZPD" kept as var "admD"
  When cgpay posts "signup-co" with:
  | ssid  | coType | fullName | email | zip   | phone        | selling | sellCG | founded    | federalId  | agreementAccepted |*
  | %admD | 3      | New Co   | d@    | 01004 | 413-253-0004 | Fish    | 1      | 2020-01-15 | 04-3849283 | 1                 |
  Then we reply "ok" with JSON values:
  | url |*1
  | ?   |
  And these "u_relations":
  | main | agent | num | permission |*
  | .AAA | .ZPD  |   1 | manage     |

Scenario: An administrator who may not help with signup tries to
  Given members:
  | uid  | fullName | email | flags        |*
  | .ZPD | Dee Four | dd@   | ok,confirmed |
  And members have:
  | uid  | flags              |*
  | .ZPA | ok,confirmed,admin |
  And these "admins":
  | uid  | vKeyE     | can                    |*
  | .ZPA | DEV_VKEYE | v,seeAccts,manageAccts |
  And member ".ZPA" has a live-site session for ".ZPD" kept as var "admD"
  When cgpay posts "signup-co" with:
  | ssid  | coType | fullName | email | zip   | phone        | selling | sellCG | founded    | federalId  | agreementAccepted |*
  | %admD | 3      | New Co   | d@    | 01004 | 413-253-0004 | Fish    | 1      | 2020-01-15 | 04-3849283 | 1                 |
  Then we reply "syntax" with field error "form": "You cannot open an account for this member."
  And count "u_relations" is 1

# Rule: a visitor's answers are checked and sealed, and no company is made yet

Scenario: A visitor describes a company
  When cgpay posts "signup-co" with:
  | coType | fullName | email | zip   | phone        | selling | sellCG | founded    | federalId  | agreementAccepted |*
  | 3      | New Co   | d@    | 01004 | 413-253-0004 | Fish    | 1      | 2020-01-15 | 04-3849283 | 1                 |
  Then we reply "ok" with JSON values:
  | co | coName |*1
  | ?  | New Co |
  And count "u_relations" is 1

# Rule: bad answers are refused as PHP's form refuses them, and a session that has ended makes nothing

Scenario: The company's federal ID is too short
  When cgpay posts "signup-co" with:
  | ssid   | coType | fullName | email | zip   | phone        | selling | sellCG | founded    | federalId | agreementAccepted |*
  | %sessA | 3      | New Co   | d@    | 01004 | 413-253-0004 | Fish    | 1      | 2020-01-15 | 04-38492  | 1                 |
  Then we reply "syntax" with field error "federalId": "bad federal id"
  And count "u_relations" is 1

Scenario: The member does not accept the agreement
  When cgpay posts "signup-co" with:
  | ssid   | coType | fullName | email | zip   | phone        | selling | sellCG | founded    | federalId  |*
  | %sessA | 3      | New Co   | d@    | 01004 | 413-253-0004 | Fish    | 1      | 2020-01-15 | 04-3849283 |
  Then we reply "syntax" with field error "agreementAccepted": "You must agree to the Common Good Agreement to continue."

Scenario: The session has ended
  When cgpay posts "signup-co" with:
  | ssid   | coType | fullName | email | zip   | phone        | selling | sellCG | founded    | federalId  | agreementAccepted |*
  | nosuch | 3      | New Co   | d@    | 01004 | 413-253-0004 | Fish    | 1      | 2020-01-15 | 04-3849283 | 1                 |
  Then we reply "unauth" with JSON values:
  | error       |*1
  | bad-session |
  And count "u_relations" is 1
