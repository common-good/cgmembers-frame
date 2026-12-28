Feature: CGPay sign-in endpoints
AS the node cgpay app
I WANT PHP to tell me about the account, send the passcode, store a new password hash and make the store app's token
SO node can run the whole sign-in itself, for the website and the store app.

Setup:
  Given members:
  | uid  | fullName     | email | phone  | cc  | cc2  | flags    | pass |*
  | .ZPA | Abe One      | a@    | +20001 | ccA | ccA2 | ok,admin | Aa1  |
  | .ZPB | Bea Two      | b@    | +20002 | ccB | ccB2 | ok,mfa   | Bb2  |
  | .ZPC | Coco Co      | c@    | +20003 | ccC |      | ok,co    |      |
  | .ZPD | Dana Fiveson | dana@ | +20004 | ccD |      |          | Dd4  |
  And these "u_relations":
  | main | agent | num | permission |*
  | .ZPC | .ZPB  |   1 | manage     |
  And member ".ZPB" has "card" steps done: "all"

# Rule: lookup names the account and what the sign-in must know about it

Scenario: The node app looks up a member who uses the passcode
  When cgpay posts "lookup" with:
  | identifier |*
  | b@         |
  Then we reply "ok" with JSON values:
  | uid  | ok | co | admin | mfa | strong |*1
  | .ZPB | 1  | 0  | 0     | 1   | 0      |

Scenario: The node app looks up a member who may not sign in and learns the words the password must avoid
  When cgpay posts "lookup" with:
  | identifier |*
  | dana@      |
  Then we reply "ok" with JSON values:
  | uid  | ok | avoid                    |*1
  | .ZPD | 0  | ["Dana","Fiveson","dana"] |

Scenario: The node app looks up an administrator and a company
  When cgpay posts "lookup" with:
  | identifier |*
  | .ZPA       |
  Then we reply "ok" with JSON values:
  | uid  | admin | co |*1
  | .ZPA | 1     | 0  |
  When cgpay posts "lookup" with:
  | identifier |*
  | c@         |
  Then we reply "ok" with JSON values:
  | uid  | co |*1
  | .ZPC | 1  |

Scenario: The node app looks up an unknown account
  When cgpay posts "lookup" with:
  | identifier |*
  | nobody     |
  Then we reply "notfound"

# Rule: send-code only sends; node keeps the codes and their limits

Scenario: The node app asks to email a sign-in passcode
  When cgpay posts "send-code" with:
  | uid  | code     | purpose | channel |*
  | .ZPB | 12345678 | signin  | email |
  Then we reply "ok" with JSON:
  | channel |*
  | email   |
  And we email "confirm-signin" to member ".ZPB" with subs:
  | nonce    |*
  | 12345678 |

Scenario: The node app asks to text a sign-in passcode
  When cgpay posts "send-code" with:
  | uid  | code     | purpose | channel |*
  | .ZPB | 12345678 | signin  | sms     |
  Then we reply "ok" with JSON:
  | channel |*
  | email   |
  And we email "confirm-signin" to member ".ZPB" with subs:
  | nonce    |*
  | 12345678 |

Scenario: The node app asks to email a reset code
  When cgpay posts "send-code" with:
  | uid  | code   | purpose | channel |*
  | .ZPB | 123456 | reset   | email |
  Then we reply "ok" with JSON:
  | channel |*
  | email   |
  And we email "reset-code" to member ".ZPB" with subs:
  | code   |*
  | 123456 |

Scenario: The node app asks to send a sign-in passcode to an account that had many today
  Given member ".ZPB" was sent 30 sign-in codes today
  When cgpay posts "send-code" with:
  | uid  | code     | purpose | channel |*
  | .ZPB | 12345678 | signin  | email |
  Then we reply "ok" with JSON:
  | channel |*
  | %NUL    |

Scenario: The node app asks to send a passcode of the wrong length or for no purpose
  When cgpay posts "send-code" with:
  | uid  | code   | purpose | channel |*
  | .ZPB | 123456 | signin  | email |
  Then we reply "syntax"
  When cgpay posts "send-code" with:
  | uid  | code     | purpose | channel |*
  | .ZPB | 12345678 | other   | email |
  Then we reply "syntax"

# Rule: rehash stores a new hash of the same password only while the old one is still stored

Scenario: The node app stores a new hash after a sign-in with an older kind of hash
  Given member ".ZPB" has an old-style hash of password "Bb2"
  And var "old" is the password hash of ".ZPB"
  And var "new" is a new hash of password "Bb2"
  When cgpay posts "rehash" with:
  | uid  | old  | hash |*
  | .ZPB | %old | %new |
  Then we reply "ok" with JSON values:
  | ok |*1
  | 1  |
  And member ".ZPB" password hash is "argon2id"

Scenario: The node app's new hash is not stored once the password has changed
  Given member ".ZPB" has an old-style hash of password "Bb2"
  And var "old" is the password hash of ".ZPB"
  And var "new" is a new hash of password "Bb2"
  And member ".ZPB" has an old-style hash of password "Bb2changed"
  When cgpay posts "rehash" with:
  | uid  | old  | hash |*
  | .ZPB | %old | %new |
  Then we reply "ok" with JSON values:
  | ok |*1
  | 0  |
  And member ".ZPB" password hash is "old-style"

Scenario: The node app's new hash must be argon2id
  Given var "old" is the password hash of ".ZPB"
  When cgpay posts "rehash" with:
  | uid  | old  | hash        |*
  | .ZPB | %old | notArgon2id |
  Then we reply "syntax"

# Rule: issue makes the store app's token once node has checked the sign-in

Scenario: The node app asks for a token for a trusted device acting for a company
  When cgpay posts "issue" with:
  | uid  | label | deviceKey | trust | actFor |*
  | .ZPB | Pixel | key2      | 1     | .ZPC   |
  Then we reply "ok" with JSON values:
  | token | uid  | account |*1
  | ?     | .ZPB | .ZPC    |
  And these "app_tokens":
  | uid  | label | trusted |*
  | .ZPB | Pixel | 1       |

Scenario: The node app asks for a token acting for an account the member may not act for
  When cgpay posts "issue" with:
  | uid  | label | deviceKey | trust | actFor |*
  | .ZPA | Pixel | key1      | 0     | .ZPC   |
  Then we reply "ok" with JSON values:
  | token | uid  |*1
  | ?     | .ZPA |
  And these "app_tokens":
  | uid  | label | trusted |*
  | .ZPA | Pixel | 0       |

Scenario: The node app asks for a token for an account that may not sign in
  When cgpay posts "issue" with:
  | uid  | label | deviceKey | trust |*
  | .ZPD | Pixel | key4      | 0     |
  Then we reply "forbidden" with JSON values:
  | error  |*1
  | not-ok |
  And count "app_tokens" is 0

# Rule: card-lookup names the cardholder and the card's account

Scenario: The node app looks up a real company card
  Given var "card" is the "real" card of ".ZPC:.ZPB"
  When cgpay posts "card-lookup" with:
  | qr    |*
  | %card |
  Then we reply "ok" with JSON values:
  | uid  | ok | mfa | actFor | demo |*1
  | .ZPB | 1  | 1   | .ZPC   | 0    |

Scenario: The node app looks up a real personal card
  Given var "card" is the "real" card of ".ZPB"
  When cgpay posts "card-lookup" with:
  | qr    |*
  | %card |
  Then we reply "ok" with JSON values:
  | uid  | ok | actFor | demo |*1
  | .ZPB | 1  | .ZPB   | 0    |

Scenario: The node app looks up a test card on a server that is not demo
  Given var "card" is the "test" card of ".ZPB"
  When cgpay posts "card-lookup" with:
  | qr    |*
  | %card |
  Then we reply "denied" with JSON values:
  | error      |*1
  | wrong-kind |

Scenario: The node app looks up something that is not a card
  When cgpay posts "card-lookup" with:
  | qr      |*
  | garbage |
  Then we reply "unauth" with JSON values:
  | error    |*1
  | bad-card |

Scenario: The node app looks up an administrator's card
  Given this server is online
  And members have:
  | uid  | flags    |*
  | .ZPB | ok,admin |
  And var "card" is the "real" card of ".ZPB"
  When cgpay posts "card-lookup" with:
  | qr    |*
  | %card |
  Then we reply "forbidden" with JSON values:
  | error      |*1
  | admin-card |
