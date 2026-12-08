Feature: CGPay reset endpoints
AS the node cgpay app
I WANT PHP to send reset codes and set passwords for me
SO members can recover their accounts, with the codes and limits all kept on the node side.

Setup:
  Given members:
  | uid  | fullName | email | phone        | flags                                |*
  | .ZPB | Bea Two  | b@    | +14135550102 | member,confirmed,ok,carded,ided,debt |
  | .ZPC | Citre    | c@    | +14135550103 | member,confirmed,ok,carded,ided,debt,co |

# Rule: reset-deliver only sends; it does not decide anything

Scenario: The node app asks to email a reset code
  When cgpay posts "reset-deliver" with:
  | uid  | channel | code   |*
  | .ZPB | email   | 123456 |
  Then we reply "ok" with JSON:
  | channel |*
  | email   |
  And we email "reset-code" to member ".ZPB" with subs:
  | code   |*
  | 123456 |

Scenario: The node app asks to text a reset code but texting is not available
  When cgpay posts "reset-deliver" with:
  | uid  | channel | code   |*
  | .ZPB | sms     | 123456 |
  Then we reply "ok" with JSON:
  | channel |*
  | email   |
  And we email "reset-code" to member ".ZPB" with subs:
  | code   |*
  | 123456 |

Scenario: The node app asks to send a code to an account that had many today
  Given member ".ZPB" was sent 12 reset codes today
  When cgpay posts "reset-deliver" with:
  | uid  | channel | code   |*
  | .ZPB | email   | 123456 |
  Then we reply "ok" with JSON:
  | channel |*
  | %NUL    |

Scenario: The node app asks to send a code to a company-only account
  When cgpay posts "reset-deliver" with:
  | uid  | channel | code   |*
  | .ZPC | email   | 123456 |
  Then we reply "ok" with JSON:
  | channel |*
  | %NUL    |

Scenario: The node app asks to send a code to a nonexistent account
  When cgpay posts "reset-deliver" with:
  | uid  | channel | code   |*
  | .ZZY | email   | 123456 |
  Then we reply "ok" with JSON:
  | channel |*
  | %NUL    |

Scenario: The node app asks to send a malformed code
  When cgpay posts "reset-deliver" with:
  | uid  | channel | code |*
  | .ZPB | email   | 12   |
  Then we reply "syntax"

# Rule: reset-complete sets the password only for a reset that node just verified

Scenario: The node app completes a verified reset
  Given these "reset_codes":
  | id | uid  | codeHash | expires | tries | channel | created | usedAt  |*
  | 7  | .ZPB | x        | %now+9n | 0     | email   | %now-1n | %now-1n |
  When cgpay posts "reset-complete" with:
  | resetId | uid  | newPassword |*
  | 7       | .ZPB | Tulip-Rain-42   |
  Then we reply "ok" with JSON:
  | ok   |*
  | true |
  And count "reset_codes" is 0
  And we email "password-changed" to member ".ZPB" with subs:
  | subject |*
  |         |

Scenario: The node app completes a reset that was never verified
  Given these "reset_codes":
  | id | uid  | codeHash | expires | tries | channel | created |*
  | 7  | .ZPB | x        | %now+9n | 0     | email   | %now-1n |
  When cgpay posts "reset-complete" with:
  | resetId | uid  | newPassword |*
  | 7       | .ZPB | Tulip-Rain-42   |
  Then we reply "forbidden"
  And count "reset_codes" is 1

Scenario: The node app completes a reset for the wrong account
  Given these "reset_codes":
  | id | uid  | codeHash | expires | tries | channel | created | usedAt  |*
  | 7  | .ZPB | x        | %now+9n | 0     | email   | %now-1n | %now-1n |
  When cgpay posts "reset-complete" with:
  | resetId | uid  | newPassword |*
  | 7       | .ZPC | Tulip-Rain-42   |
  Then we reply "forbidden"

Scenario: The node app completes a reset too late
  Given these "reset_codes":
  | id | uid  | codeHash | expires | tries | channel | created | usedAt   |*
  | 7  | .ZPB | x        | %now+9n | 0     | email   | %now-1n | %now-10n |
  When cgpay posts "reset-complete" with:
  | resetId | uid  | newPassword |*
  | 7       | .ZPB | Tulip-Rain-42   |
  Then we reply "forbidden"

Scenario: The node app completes a verified reset with a short password
  Given these "reset_codes":
  | id | uid  | codeHash | expires | tries | channel | created | usedAt  |*
  | 7  | .ZPB | x        | %now+9n | 0     | email   | %now-1n | %now-1n |
  When cgpay posts "reset-complete" with:
  | resetId | uid  | newPassword |*
  | 7       | .ZPB | short       |
  Then we reply "syntax"
  And count "reset_codes" is 1

Scenario: The node app completes a verified reset with a weak password
  Given these "reset_codes":
  | id | uid  | codeHash | expires | tries | channel | created | usedAt  |*
  | 7  | .ZPB | x        | %now+9n | 0     | email   | %now-1n | %now-1n |
  When cgpay posts "reset-complete" with:
  | resetId | uid  | newPassword |*
  | 7       | .ZPB | newpass99   |
  Then we reply "syntax" with field error "newPassword": "weak pass"
  And count "reset_codes" is 1

# Rule: The node app's notices to the staff about one member are limited to 5 an hour

Scenario: The node app tells the staff something about a member
  When cgpay posts "tell" with:
  | to    | message           | topic       | uid  |*
  | admin | Bea changed prefs | preferences | .ZPB |
  Then we reply "ok" with JSON:
  | sent |*
  | 1    |
  And we tell Admin "preferences" with subs:
  | topic       | uid  |*
  | preferences | .ZPB |

Scenario: The node app asks a member to correct the name or SSN the IRS could not match
  When cgpay posts "tell" with:
  | to     | message      | topic   | uid  |*
  | member | tin mismatch | account | .ZPB |
  Then we reply "ok" with JSON:
  | sent |*
  | 1    |
  And we notice "tin mismatch" to member ".ZPB"

Scenario: The node app may send a member only the notices allowed for it
  When cgpay posts "tell" with:
  | to     | message      | topic   | uid  |*
  | member | you won      | account | .ZPB |
  Then we reply "syntax" with: "?"

Scenario: The node app's sixth notice about a member in an hour is refused
  Given these "flood":
  | event      | identifier | timestamp | expiration |*
  | cgpay_tell | .ZPB       | %now      | %now+1h    |
  | cgpay_tell | .ZPB       | %now      | %now+1h    |
  | cgpay_tell | .ZPB       | %now      | %now+1h    |
  | cgpay_tell | .ZPB       | %now      | %now+1h    |
  | cgpay_tell | .ZPB       | %now      | %now+1h    |
  When cgpay posts "tell" with:
  | to    | message           | topic       | uid  |*
  | admin | Bea changed prefs | preferences | .ZPB |
  Then we reply "toomany" with JSON values:
  | error    |*1
  | flooding |
