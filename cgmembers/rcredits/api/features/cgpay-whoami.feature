Feature: CGPay whoami messages
AS a member
I WANT the messages PHP leaves for me to show on the node page I land on
SO I see them in context, for example after PHP sends me to the dashboard.

Setup:
  Given members:
  | uid  | fullName | flags                                |*
  | .ZPB | Bea Two  | member,confirmed,ok,carded,ided,debt |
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
