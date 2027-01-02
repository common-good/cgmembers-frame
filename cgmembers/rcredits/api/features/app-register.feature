Feature: App Cash Register
AS a manager of a company
I WANT to leave the store app on the company's account, as a cash register
SO a cashier can charge customers but reach nothing else: not the company's dashboard, its money, or my own accounts
# The app locks its token to the company (/cgpay/lock); the server then gives that token the company alone, until a manager
# unlocks it for a while (/cgpay/unlock, with the token owner's password or a manager's card).

Setup:
  Given members:
  | uid  | fullName | phone  | email | cc  | cc2  | flags  | pass | city | state | balance |*
  | .ZPA | Abe One  | +20001 | a@    | ccA | ccA2 | ok     | Aa1  | Aton | AL    | 0       |
  | .ZPB | Bea Two  | +20002 | b@    | ccB | ccB2 | ok     | Bb2  | Bton | MA    | 0       |
  | .ZPC | Coco Co  | +20003 | c@    | ccC |      | ok,co  |      | Cton | CA    | 1000    |
  | .ZPD | Dee Four | +20004 | d@    | ccD |      | ok     |      | Dton | DE    | 1000    |
  | .ZPF | Flo Six  | +20006 | f@    | ccF | ccF2 | ok     | Ff6  | Fton | FL    | 0       |
  And these "u_relations":
  | main | agent | num | permission |*
  | .ZPC | .ZPA  |   1 | manage     |
  | .ZPC | .ZPB  |   2 | manage     |
  | .ZPC | .ZPF  |   3 | buy        |
  And member ".ZPA" has "card" steps done: "all"
  And member ".ZPB" has "card" steps done: "all"
  And member ".ZPF" has "card" steps done: "all"
  And cgpay posts "signin" with:
  | identifier | password | label |*
  | .ZPA       | Aa1      | Pixel |
  And reply "token" is kept as var "token"

# Rule: The app acts for a company only for its managers.

Scenario: A manager gets the company with their own account
  When cgpay posts "device" with:
  | token  |*
  | %token |
  Then reply list "accounts" is:
  | uid  | name    |*
  | .ZPA | Abe One |
  | .ZPC | Coco Co |

Scenario: Someone who may buy for a company but not manage it does not get the company
  Given cgpay posts "signin" with:
  | identifier | password | label |*
  | .ZPF       | Ff6      | Pixel |
  And reply "token" is kept as var "token"
  When cgpay posts "device" with:
  | token  |*
  | %token |
  Then reply list "accounts" is:
  | uid  |*
  | .ZPF |

Scenario: Someone who does not manage the company cannot make the app its cash register
  Given cgpay posts "signin" with:
  | identifier | password | label |*
  | .ZPF       | Ff6      | Pixel |
  And reply "token" is kept as var "token"
  When cgpay posts "lock" with:
  | token  | account |*
  | %token | .ZPC    |
  Then we reply "forbidden" with JSON values:
  | error       |*1
  | not-allowed |

Scenario: A personal account cannot be a cash register
  When cgpay posts "lock" with:
  | token  | account |*
  | %token | .ZPA    |
  Then we reply "forbidden" with JSON values:
  | error       |*1
  | not-allowed |

# Rule: A locked token works for its company alone.

Scenario: A manager makes the app the company's cash register
  When cgpay posts "lock" with:
  | token  | account |*
  | %token | .ZPC    |
  Then we reply "ok" with JSON values:
  | uid  | lockedTo | admin |*1
  | .ZPA | .ZPC   | 0     |
  And reply list "accounts" is:
  | uid  |*
  | .ZPC |
  And these "app_tokens":
  | uid  | lockedTo | unlockedUntil |*
  | .ZPA | .ZPC     |               |

Scenario: A locked token gets only the company's credentials and its member's name
  Given cgpay posts "lock" with:
  | token  | account |*
  | %token | .ZPC    |
  When cgpay posts "device" with:
  | token  |*
  | %token |
  Then we reply "ok" with JSON values:
  | uid  | name    | lockedTo |*1
  | .ZPA | Abe One | .ZPC     |
  And reply list "accounts" is:
  | uid  |*
  | .ZPC |

Scenario: A locked token opens no live page
  Given cgpay posts "lock" with:
  | token  | account |*
  | %token | .ZPC    |
  When cgpay posts "enter" with:
  | account | token  |*
  | .ZPC    | %token |
  Then we reply "forbidden" with JSON values:
  | error  |*1
  | locked |
  And count "app_codes" is 0

Scenario: A locked token cannot fetch another account
  Given cgpay posts "lock" with:
  | token  | account |*
  | %token | .ZPC    |
  When cgpay posts "account" with:
  | token  | who  |*
  | %token | .ZPA |
  Then we reply "forbidden" with JSON values:
  | error  |*1
  | locked |

Scenario: A locked token cannot unlock itself
  Given cgpay posts "lock" with:
  | token  | account |*
  | %token | .ZPC    |
  When cgpay posts "lock" with:
  | token  | account |*
  | %token | 0       |
  Then we reply "forbidden" with JSON values:
  | error  |*1
  | locked |
  And these "app_tokens":
  | uid  | lockedTo |*
  | .ZPA | .ZPC     |

# Rule: A manager's card, or the token owner's password, unlocks the token until it goes unused for two minutes.
# Another manager's card opens only the company; the token owner's password or own card opens everything.

Scenario: Another manager's card unlocks the cash register
  Given cgpay posts "lock" with:
  | token  | account |*
  | %token | .ZPC    |
  And var "card" is the "real" card of ".ZPB"
  When cgpay posts "unlock" with:
  | token  | qr    |*
  | %token | %card |
  Then we reply "ok" with JSON values:
  | ok | unlockedBy | uid  | lockedTo |*1
  | 1  | .ZPB       | .ZPA | 0        |
  And reply list "accounts" is:
  | uid  |*
  | .ZPC |
  And these "app_tokens":
  | uid  | lockedTo | unlockedUntil | unlockedAt | unlockedBy |*
  | .ZPA | .ZPC     | %now+2n       | %now       | .ZPB       |

Scenario: Another manager's unlock opens the company's live page
  Given cgpay posts "lock" with:
  | token  | account |*
  | %token | .ZPC    |
  And var "card" is the "real" card of ".ZPB"
  And cgpay posts "unlock" with:
  | token  | qr    |*
  | %token | %card |
  When cgpay posts "enter" with:
  | account | token  |*
  | .ZPC    | %token |
  Then we reply "ok" with JSON values:
  | to        |*1
  | dashboard |

Scenario: Another manager's unlock opens none of the token owner's other accounts
  Given cgpay posts "lock" with:
  | token  | account |*
  | %token | .ZPC    |
  And var "card" is the "real" card of ".ZPB"
  And cgpay posts "unlock" with:
  | token  | qr    |*
  | %token | %card |
  When cgpay posts "enter" with:
  | account | token  |*
  | .ZPA    | %token |
  Then we reply "forbidden" with JSON values:
  | error  |*1
  | locked |

Scenario: Another manager's unlock cannot let the cash register go
  Given cgpay posts "lock" with:
  | token  | account |*
  | %token | .ZPC    |
  And var "card" is the "real" card of ".ZPB"
  And cgpay posts "unlock" with:
  | token  | qr    |*
  | %token | %card |
  When cgpay posts "lock" with:
  | token  | account |*
  | %token | 0       |
  Then we reply "forbidden" with JSON values:
  | error  |*1
  | locked |

Scenario: The token owner's own card unlocks everything
  Given cgpay posts "lock" with:
  | token  | account |*
  | %token | .ZPC    |
  And var "card" is the "real" card of ".ZPA"
  When cgpay posts "unlock" with:
  | token  | qr    |*
  | %token | %card |
  Then we reply "ok" with JSON values:
  | ok | unlockedBy | lockedTo |*1
  | 1  | .ZPA       | 0        |
  And reply list "accounts" is:
  | uid  |*
  | .ZPA |
  | .ZPC |

Scenario: A company card of a manager unlocks the cash register
  Given cgpay posts "lock" with:
  | token  | account |*
  | %token | .ZPC    |
  And var "card" is the "real" card of ".ZPC:.ZPB"
  When cgpay posts "unlock" with:
  | token  | qr    |*
  | %token | %card |
  Then we reply "ok" with JSON values:
  | ok | unlockedBy | lockedTo |*1
  | 1  | .ZPB | 0      |

Scenario: The card of someone who does not manage the company does not unlock
  Given cgpay posts "lock" with:
  | token  | account |*
  | %token | .ZPC    |
  And var "card" is the "real" card of ".ZPF"
  When cgpay posts "unlock" with:
  | token  | qr    |*
  | %token | %card |
  Then we reply "forbidden" with JSON values:
  | error       |*1
  | not-manager |

Scenario: A test card does not unlock a real cash register
  Given cgpay posts "lock" with:
  | token  | account |*
  | %token | .ZPC    |
  And var "card" is the "test" card of ".ZPB"
  When cgpay posts "unlock" with:
  | token  | qr    |*
  | %token | %card |
  Then we reply "denied" with JSON values:
  | error      |*1
  | wrong-kind |

Scenario: A card does not unlock a token that is not locked
  Given var "card" is the "real" card of ".ZPB"
  When cgpay posts "unlock" with:
  | token  | qr    |*
  | %token | %card |
  Then we reply "forbidden" with JSON values:
  | error      |*1
  | not-locked |

Scenario: The token owner's password unlocks the cash register
  Given cgpay posts "lock" with:
  | token  | account |*
  | %token | .ZPC    |
  When cgpay posts "unlock" with:
  | token  | password |*
  | %token | Aa1      |
  Then we reply "ok" with JSON values:
  | ok | unlockedBy | lockedTo |*1
  | 1  | .ZPA | 0      |

Scenario: An unlock ends after two minutes without use
  Given cgpay posts "lock" with:
  | token  | account |*
  | %token | .ZPC    |
  And cgpay posts "unlock" with:
  | token  | password |*
  | %token | Aa1      |
  And the time now is "%now+3n"
  When cgpay posts "device" with:
  | token  |*
  | %token |
  Then we reply "ok" with JSON values:
  | lockedTo |*1
  | .ZPC   |

Scenario: An unlock in use lasts
  Given cgpay posts "lock" with:
  | token  | account |*
  | %token | .ZPC    |
  And cgpay posts "unlock" with:
  | token  | password |*
  | %token | Aa1      |
  And the time now is "%now+1n"
  And cgpay posts "device" with:
  | token  |*
  | %token |
  And the time now is "%now+3n"
  When cgpay posts "device" with:
  | token  |*
  | %token |
  Then we reply "ok" with JSON values:
  | lockedTo |*1
  | 0      |

Scenario: An unlock in use ends five minutes after it began
  Given cgpay posts "lock" with:
  | token  | account |*
  | %token | .ZPC    |
  And cgpay posts "unlock" with:
  | token  | password |*
  | %token | Aa1      |
  And the time now is "%now+2n"
  And cgpay posts "device" with:
  | token  |*
  | %token |
  And the time now is "%now+4n"
  And cgpay posts "device" with:
  | token  |*
  | %token |
  And the time now is "%now+6n"
  When cgpay posts "device" with:
  | token  |*
  | %token |
  Then we reply "ok" with JSON values:
  | lockedTo |*1
  | .ZPC   |

Scenario: Locking again ends the unlock
  Given cgpay posts "lock" with:
  | token  | account |*
  | %token | .ZPC    |
  And cgpay posts "unlock" with:
  | token  | password |*
  | %token | Aa1      |
  When cgpay posts "lock" with:
  | token  |*
  | %token |
  Then we reply "ok" with JSON values:
  | lockedTo |*1
  | .ZPC   |

Scenario: A request already under way when the cash register locks again does not undo the lock
  Given cgpay posts "lock" with:
  | token  | account |*
  | %token | .ZPC    |
  And cgpay posts "unlock" with:
  | token  | password |*
  | %token | Aa1      |
  And a request has read the app token of ".ZPA"
  And cgpay posts "lock" with:
  | token  |*
  | %token |
  When that request uses the app token
  Then these "app_tokens":
  | uid  | lockedTo | unlockedUntil |*
  | .ZPA | .ZPC     |               |

Scenario: An unlocked cash register can be let go
  Given cgpay posts "lock" with:
  | token  | account |*
  | %token | .ZPC    |
  And cgpay posts "unlock" with:
  | token  | password |*
  | %token | Aa1      |
  When cgpay posts "lock" with:
  | token  | account |*
  | %token | 0       |
  Then we reply "ok" with JSON values:
  | lockedTo |*1
  | 0      |
  And these "app_tokens":
  | uid  | lockedTo |*
  | .ZPA |          |

# Rule: A locked cash register charges for its company, and pays only after a manager's card unlocked it.

Scenario: A locked cash register charges
  Given cgpay posts "lock" with:
  | token  | account |*
  | %token | .ZPC    |
  When cgpay posts "tx" with:
  | token  | amount | actorId  | otherId | description | created | proof                       | offline | pending |*
  | %token | 12     | L6VMDCC0 | K6VMDCD | stuff       | %now    | L6VMDCC012.00K6VMDCDccD%now | 0       | 0       |
  Then we reply "ok" with JSON:
  | ok   | message                   | balance |*
  | true | You charged Dee Four $12. | 988     |
  And these "txs":
  | actorId | uid1 | uid2 | agt2 | amt | for2  |*
  | .ZPC    | .ZPD | .ZPC | .ZPA | 12  | stuff |

Scenario: A locked cash register undoes a charge
  Given these "txs":
  | xid | actorId | uid1 | uid2 | agt1 | agt2 | amt | for2  | created | flags |*
  | 1   | .ZPC    | .ZPD | .ZPC | .ZPD | .ZPA | 12  | stuff | %now0   |       |
  And cgpay posts "lock" with:
  | token  | account |*
  | %token | .ZPC    |
  When cgpay posts "tx" with:
  | token  | amount | actorId  | otherId | description | created | proof                        | offline | pending |*
  | %token | -12    | L6VMDCC0 | K6VMDCD | stuff       | %now0   | L6VMDCC012.00K6VMDCDccD%now0 | 0       | 0       |
  Then we reply "ok" with JSON:
  | ok   | message |*
  | true | deleted |

Scenario: A locked cash register does not pay
  Given cgpay posts "lock" with:
  | token  | account |*
  | %token | .ZPC    |
  When cgpay posts "tx" with:
  | token  | amount | actorId  | otherId | description | created | proof                        | offline | pending |*
  | %token | -12    | L6VMDCC0 | K6VMDCD | stuff       | %now    | L6VMDCC0-12.00K6VMDCDccD%now | 1       | 0       |
  Then we reply "forbidden" with JSON values:
  | error  |*1
  | locked |
  And count "txs" is 0
  And these "tx_bads":
  | actorId  | otherId | amount | offline | problem                                                |*
  | L6VMDCC0 | K6VMDCD | -12    | 1       | This device is a cash register. Only a manager can pay from it. |

Scenario: A manager's card lets a locked cash register pay offline
  Given cgpay posts "lock" with:
  | token  | account |*
  | %token | .ZPC    |
  When cgpay posts "tx" with:
  | token  | amount | actorId  | otherId | description | created | proof                        | offline | pending | manager | managerProof                 |*
  | %token | -12    | L6VMDCC0 | K6VMDCD | stuff       | %now    | L6VMDCC0-12.00K6VMDCDccD%now | 1       | 0       | K6VMDCB | L6VMDCC0-12.00K6VMDCDccB%now |
  Then we reply "ok" with JSON:
  | ok   | message                | balance |*
  | true | You paid Dee Four $12. | 1012    |
  And these "txs":
  | actorId | actorAgentId | uid1 | uid2 | amt | for2  |*
  | .ZPC    | .ZPB         | .ZPC | .ZPD | 12  | stuff |

Scenario: A payment from an unlocked cash register names the manager who unlocked it
  Given cgpay posts "lock" with:
  | token  | account |*
  | %token | .ZPC    |
  And var "card" is the "real" card of ".ZPB"
  And cgpay posts "unlock" with:
  | token  | qr    |*
  | %token | %card |
  When cgpay posts "tx" with:
  | token  | amount | actorId  | otherId | description | created | proof                        | offline | pending |*
  | %token | -12    | L6VMDCC0 | K6VMDCD | stuff       | %now    | L6VMDCC0-12.00K6VMDCDccD%now | 0       | 0       |
  Then we reply "ok" with JSON:
  | ok   | message                | balance |*
  | true | You paid Dee Four $12. | 1012    |
  And these "txs":
  | actorId | actorAgentId | uid1 | uid2 | amt | for2  |*
  | .ZPC    | .ZPB         | .ZPC | .ZPD | 12  | stuff |

Scenario: The card of someone who does not manage the company does not let it pay
  Given cgpay posts "lock" with:
  | token  | account |*
  | %token | .ZPC    |
  When cgpay posts "tx" with:
  | token  | amount | actorId  | otherId | description | created | proof                        | offline | pending | manager | managerProof                 |*
  | %token | -12    | L6VMDCC0 | K6VMDCD | stuff       | %now    | L6VMDCC0-12.00K6VMDCDccD%now | 1       | 0       | K6VMDCF | L6VMDCC0-12.00K6VMDCDccF%now |
  Then we reply "forbidden" with JSON values:
  | error  |*1
  | locked |
  And count "txs" is 0

Scenario: A manager's proof made with another card does not let it pay
  Given cgpay posts "lock" with:
  | token  | account |*
  | %token | .ZPC    |
  When cgpay posts "tx" with:
  | token  | amount | actorId  | otherId | description | created | proof                        | offline | pending | manager | managerProof                 |*
  | %token | -12    | L6VMDCC0 | K6VMDCD | stuff       | %now    | L6VMDCC0-12.00K6VMDCDccD%now | 1       | 0       | K6VMDCB | L6VMDCC0-12.00K6VMDCDccD%now |
  Then we reply "forbidden" with JSON values:
  | error  |*1
  | locked |

Scenario: A cash register acts only for its company
  Given cgpay posts "lock" with:
  | token  | account |*
  | %token | .ZPC    |
  When cgpay posts "tx" with:
  | token  | amount | actorId | otherId | description | created | proof                      | offline | pending |*
  | %token | 12     | K6VMDCA | K6VMDCD | stuff       | %now    | K6VMDCA12.00K6VMDCDccD%now | 0       | 0       |
  Then we reply "forbidden" with JSON values:
  | error     |*1
  | bad-actor |
  And count "txs" is 0

# Rule: A card that was cancelled, or whose holder no longer manages the company, does not unlock.

Scenario: A manager's lost card is cancelled
  Given cgpay posts "lock" with:
  | token  | account |*
  | %token | .ZPC    |
  And var "old" is the "real" card of ".ZPB"
  And member ".ZPB" card is cancelled
  And var "new" is the "real" card of ".ZPB"
  When cgpay posts "unlock" with:
  | token  | qr   |*
  | %token | %old |
  Then we reply "unauth" with JSON values:
  | error    |*1
  | bad-card |

  When cgpay posts "unlock" with:
  | token  | qr   |*
  | %token | %new |
  Then we reply "ok" with JSON values:
  | ok | unlockedBy |*1
  | 1  | .ZPB       |

# Rule: A new password signs its member out of the store app everywhere, but a cash register goes on, locked.

Scenario: A manager resets the password while the company's cash register is in use
  Given cgpay posts "lock" with:
  | token  | account |*
  | %token | .ZPC    |
  And cgpay posts "unlock" with:
  | token  | password |*
  | %token | Aa1      |
  And cgpay posts "signin" with:
  | identifier | password | label |*
  | .ZPA       | Aa1      | Own   |
  And reply "token" is kept as var "own"
  And these "reset_codes":
  | id | uid  | codeHash | expires | tries | channel | created | usedAt  |*
  | 7  | .ZPA | x        | %now+9n | 0     | email   | %now-1n | %now-1n |
  When cgpay posts "reset-complete" with:
  | resetId | uid  | newPassword   |*
  | 7       | .ZPA | Tulip-Rain-42 |
  Then these "app_tokens":
  | uid  | label | lockedTo | revoked | unlockedUntil |*
  | .ZPA | Pixel | .ZPC     |         |               |
  | .ZPA | Own   |          | %now    |               |

  When cgpay posts "device" with:
  | token |*
  | %own  |
  Then we reply "unauth" with JSON values:
  | error     |*1
  | bad-token |

  When cgpay posts "device" with:
  | token  |*
  | %token |
  Then we reply "ok" with JSON values:
  | uid  | lockedTo |*1
  | .ZPA | .ZPC     |
  And reply list "accounts" is:
  | uid  |*
  | .ZPC |

  When cgpay posts "tx" with:
  | token  | amount | actorId  | otherId | description | created | proof                       | offline | pending |*
  | %token | 12     | L6VMDCC0 | K6VMDCD | stuff       | %now    | L6VMDCC012.00K6VMDCDccD%now | 0       | 0       |
  Then count "txs" is 1

Scenario: Only the new password unlocks a cash register after a reset
  Given cgpay posts "lock" with:
  | token  | account |*
  | %token | .ZPC    |
  And these "reset_codes":
  | id | uid  | codeHash | expires | tries | channel | created | usedAt  |*
  | 7  | .ZPA | x        | %now+9n | 0     | email   | %now-1n | %now-1n |
  And cgpay posts "reset-complete" with:
  | resetId | uid  | newPassword   |*
  | 7       | .ZPA | Tulip-Rain-42 |
  When cgpay posts "unlock" with:
  | token  | password |*
  | %token | Aa1      |
  Then we reply "unauth" with JSON values:
  | error     |*1
  | bad-login |

  When cgpay posts "unlock" with:
  | token  | password      |*
  | %token | Tulip-Rain-42 |
  Then we reply "ok" with JSON values:
  | ok | unlockedBy | lockedTo |*1
  | 1  | .ZPA       | 0        |

Scenario: Another manager's unlock goes on when the token owner resets the password
  Given cgpay posts "lock" with:
  | token  | account |*
  | %token | .ZPC    |
  And var "card" is the "real" card of ".ZPB"
  And cgpay posts "unlock" with:
  | token  | qr    |*
  | %token | %card |
  And these "reset_codes":
  | id | uid  | codeHash | expires | tries | channel | created | usedAt  |*
  | 7  | .ZPA | x        | %now+9n | 0     | email   | %now-1n | %now-1n |
  When cgpay posts "reset-complete" with:
  | resetId | uid  | newPassword   |*
  | 7       | .ZPA | Tulip-Rain-42 |
  Then these "app_tokens":
  | uid  | lockedTo | revoked | unlockedUntil | unlockedBy |*
  | .ZPA | .ZPC     |         | %now+2n       | .ZPB       |
