Feature: CGPay emails
AS a tester or developer on a server that sends no email (test and dev)
I WANT to see the emails it would have sent
SO I can check them, and follow the codes and links in them.

# node's Show email page calls /cgpay/emails (server-to-server). In place of sending a message, rMail() keeps it (cg-kept-email.inc).

Setup:
  Given members:
  | uid  | fullName | email | flags                                |*
  | .ZPB | Bea Two  | b@    | member,confirmed,ok,carded,ided,debt |
  And no emails were kept

# Rule: a message that would have gone out is kept whole, with its real codes

Scenario: A member asks for a password reset code
  When cgpay posts "send-code" with:
  | uid  | code   | purpose | channel |*
  | .ZPB | 123456 | reset   | email   |
  And cgpay posts "emails" with:
  | ip        |*
  | 127.0.0.1 |
  Then the newest of 1 emails has:
  | to      | body   |*
  | Bea Two | 123456 |

Scenario: The newest message comes first
  When cgpay posts "send-code" with:
  | uid  | code   | purpose | channel |*
  | .ZPB | 123456 | reset   | email   |
  And cgpay posts "send-code" with:
  | uid  | code     | purpose | channel |*
  | .ZPB | 87654321 | signin  | email   |
  And cgpay posts "emails" with:
  | ip        |*
  | 127.0.0.1 |
  Then the newest of 2 emails has:
  | to      | body     |*
  | Bea Two | 87654321 |

Scenario: An alert to the staff is kept too
  When cgpay posts "tell" with:
  | to    | message   | topic   | uid  |*
  | admin | zzTrouble | zzTopic | .ZPB |
  And cgpay posts "emails" with:
  | ip        |*
  | 127.0.0.1 |
  Then the newest of 1 emails has:
  | to             | body      |*
  | %SUPPORT_EMAIL | zzTrouble |

# Rule: only the newest messages are kept (50) and shown (20)

Scenario: Many messages are kept
  When 53 emails are kept
  And cgpay posts "emails" with:
  | ip        |*
  | 127.0.0.1 |
  Then the newest of 20 emails has:
  | to      | subject |*
  | Bea Two | zz53    |
  And 50 emails remain

# Rule: only node may ask, and only test, dev and developers' own machines keep email: the stage and the folder of the site must both allow it

Scenario: A caller without the shared secret is refused
  When a stranger posts "emails" with:
  | ip        |*
  | 127.0.0.1 |
  Then we reply "unauth" with: "?"

Scenario: A server that is not test or dev keeps no email
  Then email is kept as follows:
  | stage   | folder  | kept |*
  | test    | test    | yes  |
  | dev     | dev     | yes  |
  | dev     |         | yes  |
  | main    | main    | no   |
  | main    | beta    | no   |
  | staging | staging | no   |
  | demo    | demo    | no   |
  | test    | main    | no   |
  | test    | beta    | no   |
  | dev     | staging | no   |
  | dev     | demo    | no   |
  | main    | test    | no   |
