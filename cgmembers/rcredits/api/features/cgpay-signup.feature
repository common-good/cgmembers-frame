Feature: CGPay signup
AS the node cgpay app
I WANT PHP to open an account from the node signup form, with the invitation the visitor came with
SO an invited member is linked to the member who invited them, as on the PHP signup form.

Setup:
  Given members:
  | uid  | fullName | email | phone        | flags        |*
  | .ZPB | Bea Two  | b@    | +14135550102 | ok,confirmed |

# Rule: an invitation by form links the new account to its inviter, confirmed in advance, and is marked used

Scenario: The node app opens an account for a visitor invited by form
  Given these "r_invites":
  | email | inviter | code   | invited |*
  | z@    | .ZPB    | codeZ1 | %today  |
  When cgpay posts "signup" with:
  | fullName | email | phone        | zip   | invitationCode | source  |*
  | Al Aargh | z@    | 413-253-0000 | 01002 | codeZ1         | a flyer |
  Then we reply "ok" with JSON values:
  | qid    | status       |*1
  | NEWAAA | verify_email |
  And members:
  | uid  | fullName | email | helper | iCode     | flags     | source  |*
  | .AAA | Al Aargh | z@    | .ZPB   | %IBY_FORM | confirmed | a flyer |
  And these "r_invites":
  | inviter | code   | invitee |*
  | .ZPB    | codeZ1 | .AAA    |

# Rule: an unknown invitation code opens the account unconfirmed, with no inviter

Scenario: The node app opens an account for a visitor with an unknown invitation code
  When cgpay posts "signup" with:
  | fullName | email | phone        | zip   | invitationCode |*
  | Al Aargh | z@    | 413-253-0000 | 01002 | nonesuch       |
  Then we reply "ok" with JSON values:
  | qid    | status       |*1
  | NEWAAA | verify_email |
  And members:
  | uid  | fullName | helper | flags |*
  | .AAA | Al Aargh | 0      |       |
