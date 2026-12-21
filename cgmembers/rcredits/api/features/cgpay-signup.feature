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

# Rule: the sources the visitor came through (the ad cookie) come before what they typed in "Referred by"

Scenario: The node app opens an account for a visitor who came through an ad and names a referrer
  When cgpay posts "signup" with:
  | fullName | email | phone        | zip   | source  | source2  |*
  | Al Aargh | z@    | 413-253-0000 | 01002 | Bea Two | cge card |
  Then we reply "ok" with JSON values:
  | qid    | status       |*1
  | NEWAAA | verify_email |
  And members:
  | uid  | fullName | source           |*
  | .AAA | Al Aargh | CGE CARD-Bea Two |

# Rule: a signed-in member can open a joint account for a new person, joined to theirs

Scenario: The node app opens a joint account for a member
  When cgpay posts "signup" with:
  | fullName | email | phone        | zip   | jointTo |*
  | Al Aargh | z@    | 413-253-0000 | 01002 | .ZPB    |
  Then we reply "ok" with JSON values:
  | qid    | status       |*1
  | NEWAAA | verify_email |
  And members:
  | uid  | fullName | legalName | email | phone        | jid  |*
  | .AAA | Al Aargh | Al Aargh  | z@    | +14132530000 | .ZPB |
  | .ZPB | Bea Two  | Bea Two   | b@    | +14135550102 | .AAA |
  And these "u_relations":
  | main | other | permission |*
  | .AAA | .ZPB  | joint      |
  | .ZPB | .AAA  | joint      |

Scenario: The node app asks for a joint account for a company
  Given members:
  | uid  | fullName | email | flags  |*
  | .ZPC | Cor Pub  | c@    | ok,co  |
  When cgpay posts "signup" with:
  | fullName | email | phone        | zip   | jointTo |*
  | Al Aargh | z@    | 413-253-0000 | 01002 | .ZPC    |
  Then we reply "syntax" with field error "form": "Only a personal account not joined yet can have a joint account."
