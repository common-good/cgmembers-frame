Feature: CGPay whoami
AS a member
I WANT the node pages to know who I am, which accounts I may switch to, and the messages PHP leaves for me
SO the account menu can change account, and I see messages in context, for example after PHP sends me to the dashboard.

Setup:
  Given members:
  | uid  | fullName | flags                                |*
  | .ZPB | Bea Two  | member,confirmed,ok,carded,ided,debt |
  | .ZPA | Abe One  | ok                                   |
  | .ZPC | Citre    | ok,co                                |
  | .ZPE | Eli Five | ok,admin                             |
  And these "u_relations":
  | main | agent | num | permission |*
  | .ZPC | .ZPB  |   1 | manage     |
  And member ".ZPE" has admin permissions: "seeAccts"
  And session "live" belongs to member ".ZPB"

# Rule: node gets the waiting messages once, as plain text

Scenario: Messages waiting in the session go to node
  Given session "live" has messages:
  | type   | text                                   |*
  | status | Your grant request has been submitted! |
  | error  | You cannot display this QR code.       |
  When cgpay posts "whoami" with:
  | ssid | messages |*
  | live | 1        |
  Then reply list "messages" is:
  | type   | text                                   |*
  | status | Your grant request has been submitted! |
  | error  | You cannot display this QR code.       |
  And session "live" has no messages

  When cgpay posts "whoami" with:
  | ssid | messages |*
  | live | 1        |
  Then reply list "messages" is empty

Scenario: Messages stay in the session when node does not ask for them
  Given session "live" has messages:
  | type   | text                                   |*
  | status | Your grant request has been submitted! |
  When cgpay posts "whoami" with:
  | ssid |*
  | live |
  Then reply list "messages" is empty
  And session "live" has messages:
  | type   | text                                   |*
  | status | Your grant request has been submitted! |

Scenario: Messages with markup reach node as plain text
  Given session "live" has messages:
  | type   | text                                  |*
  | status | Go <b>now</b> &amp; see <a href="x">it</a> |
  When cgpay posts "whoami" with:
  | ssid | messages |*
  | live | 1        |
  Then reply list "messages" is:
  | type   | text            |*
  | status | Go now & see it |

# Rule: node gets the accounts the member may switch to, as the member site's account selector shows them

Scenario: A member who manages a company gets both accounts
  When cgpay posts "whoami" with:
  | ssid |*
  | live |
  Then reply list "accounts" is:
  | qid    | name    |*
  | NEWZPB | Bea Two |
  | NEWZPC | Citre   |
  And reply "search" is "false"

Scenario: A member acting for the company gets the same accounts
  Given session "live" acts for account ".ZPC"
  When cgpay posts "whoami" with:
  | ssid |*
  | live |
  Then reply list "accounts" is:
  | qid    | name    |*
  | NEWZPB | Bea Two |
  | NEWZPC | Citre   |

Scenario: A member with one account gets just that one
  Given session "abe" belongs to member ".ZPA"
  When cgpay posts "whoami" with:
  | ssid |*
  | abe  |
  Then reply list "accounts" is:
  | qid    | name    |*
  | NEWZPA | Abe One |

Scenario: An admin who sees all accounts switches by search instead of a list
  Given session "eli" belongs to member ".ZPE"
  When cgpay posts "whoami" with:
  | ssid |*
  | eli  |
  Then reply list "accounts" is empty
  And reply "search" is "true"
