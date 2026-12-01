Feature: App Migrate
AS a member using the legacy CGPay app
I WANT my device to move to the store app on its own
SO I keep transacting without signing in again, in the same mode, for the same account
# The legacy app asks for a one-time code (/api/migrate, with the deviceId, actorId and card code it keeps) and opens the store app
# with it; the store app trades the code for a token (/cgpay/claim) that reaches only that account.

Setup:
  Given members:
  | uid  | fullName | phone  | email | cc  | cc2  | flags  | pass | city | state | balance |*
  | .ZPA | Abe One  | +20001 | a@    | ccA | ccA2 | ok     | Aa1  | Aton | AL    | 0       |
  | .ZPC | Coco Co  | +20003 | c@    | ccC |      | ok,co  |      | Cton | CA    | 1000    |
  | .ZPF | Flo Six  | +20006 | f@    | ccF | ccF2 | ok     | Ff6  | Fton | FL    | 0       |
  And these "u_relations":
  | main | agent | num | permission |*
  | .ZPC | .ZPA  |   1 | manage     |
  | .ZPC | .ZPF  |   2 | buy        |
  And member ".ZPA" has "card" steps done: "all"
  And member ".ZPF" has "card" steps done: "all"
  And member ".ZPC" has "co" steps done: "all"

# Rule: A legacy device gets a one-time code for the store app, when its card code matches.

Scenario: A legacy device asks to move to the store app
  When app posts "migrate" with:
  | version | deviceId | actorId | cardCode | selfServe | payOk  |*
  | 40206   | devA     | K6VMDCA | ccA      | false     | always |
  Then we reply "ok" with JSON values:
  | code | link |*1
  | ?    | ?    |
  And these "app_migrations":
  | uid  | account | mode                                                                           | claimed |*
  | .ZPA | .ZPA    | {"lockAccount":true,"lockSettings":true,"selfServe":false,"ownerOperated":false} |         |

Scenario: A legacy device with the wrong card code cannot move
  When app posts "migrate" with:
  | version | deviceId | actorId | cardCode |*
  | 40206   | devA     | K6VMDCA | ccX      |
  Then we reply "unauth"
  And count "app_migrations" is 0

Scenario: Asking again replaces the code
  Given app posts "migrate" with:
  | version | deviceId | actorId | cardCode |*
  | 40206   | devA     | K6VMDCA | ccA      |
  And reply "code" is kept as var "old"
  And app posts "migrate" with:
  | version | deviceId | actorId | cardCode |*
  | 40206   | devA     | K6VMDCA | ccA      |
  When cgpay posts "claim" with:
  | code |*
  | %old |
  Then we reply "unauth" with JSON values:
  | error    |*1
  | bad-code |
  And count "app_migrations" is 1

Scenario: A company's cash register keeps its mode
  When app posts "migrate" with:
  | version | deviceId | actorId  | cardCode | selfServe | payOk |*
  | 40206   | devC     | L6VMDCC0 | ccA2     | false     | scan  |
  Then these "app_migrations":
  | uid  | account | mode                                                                           |*
  | .ZPA | .ZPC    | {"lockAccount":true,"lockSettings":true,"selfServe":false,"ownerOperated":false} |

Scenario: A company's self-serve cash register stays self-serve
  When app posts "migrate" with:
  | version | deviceId | actorId  | cardCode | selfServe | payOk |*
  | 40206   | devC     | L6VMDCC0 | ccA2     | true      | never |
  Then these "app_migrations":
  | uid  | account | mode                                                                          |*
  | .ZPA | .ZPC    | {"lockAccount":true,"lockSettings":true,"selfServe":true,"ownerOperated":false} |

Scenario: A company device that could always pay becomes owner-operated
  When app posts "migrate" with:
  | version | deviceId | actorId  | cardCode | selfServe | payOk  |*
  | 40206   | devC     | L6VMDCC0 | ccA2     | false     | always |
  Then these "app_migrations":
  | uid  | account | mode                                                                          |*
  | .ZPA | .ZPC    | {"lockAccount":true,"lockSettings":true,"selfServe":false,"ownerOperated":true} |

Scenario: Someone who does not manage the company cannot move its device
  When app posts "migrate" with:
  | version | deviceId | actorId  | cardCode |*
  | 40206   | devC     | L6VMDCC1 | ccF2     |
  Then we reply "forbidden" with JSON values:
  | error       |*1
  | not-allowed |

# Rule: The store app claims the code once, for a token that reaches only that account.

Scenario: The store app claims the code
  Given app posts "migrate" with:
  | version | deviceId | actorId | cardCode |*
  | 40206   | devA     | K6VMDCA | ccA      |
  And reply "code" is kept as var "code"
  When cgpay posts "claim" with:
  | code  | label | deviceKey |*
  | %code | Pixel | key1      |
  Then we reply "ok" with JSON values:
  | token | uid  | account | lockedTo |*1
  | ?     | .ZPA | .ZPA    | 0        |
  And reply list "accounts" is:
  | uid  | name    |*
  | .ZPA | Abe One |
  And these "app_tokens":
  | uid  | label | onlyAcct | trusted |*
  | .ZPA | Pixel | .ZPA     | 0       |

Scenario: The store app claims a cash register's code
  Given app posts "migrate" with:
  | version | deviceId | actorId  | cardCode | payOk |*
  | 40206   | devC     | L6VMDCC0 | ccA2     | scan  |
  And reply "code" is kept as var "code"
  When cgpay posts "claim" with:
  | code  | label |*
  | %code | Pixel |
  Then we reply "ok" with JSON values:
  | uid  | account | admin |*1
  | .ZPA | .ZPC    | 0     |
  And reply list "accounts" is:
  | uid  | name    |*
  | .ZPC | Coco Co |

Scenario: A moved cash register locks to its company
  Given app posts "migrate" with:
  | version | deviceId | actorId  | cardCode | payOk |*
  | 40206   | devC     | L6VMDCC0 | ccA2     | scan  |
  And reply "code" is kept as var "code"
  And cgpay posts "claim" with:
  | code  | label |*
  | %code | Pixel |
  And reply "token" is kept as var "token"
  When cgpay posts "lock" with:
  | token  | account |*
  | %token | .ZPC    |
  Then we reply "ok" with JSON values:
  | lockedTo |*1
  | .ZPC     |
  And these "app_tokens":
  | uid  | onlyAcct | lockedTo |*
  | .ZPA | .ZPC     | .ZPC     |

Scenario: A code is claimed only once, and the device moves no more
  Given app posts "migrate" with:
  | version | deviceId | actorId | cardCode |*
  | 40206   | devA     | K6VMDCA | ccA      |
  And reply "code" is kept as var "code"
  And cgpay posts "claim" with:
  | code  | label |*
  | %code | Pixel |
  When cgpay posts "claim" with:
  | code  | label |*
  | %code | Pixel |
  Then we reply "unauth" with JSON values:
  | error    |*1
  | bad-code |

  When app posts "migrate" with:
  | version | deviceId | actorId | cardCode |*
  | 40206   | devA     | K6VMDCA | ccA      |
  Then we reply "forbidden" with JSON values:
  | error    |*1
  | migrated |

Scenario: A code expires after a day
  Given app posts "migrate" with:
  | version | deviceId | actorId | cardCode |*
  | 40206   | devA     | K6VMDCA | ccA      |
  And reply "code" is kept as var "code"
  And the time now is "%now+25h"
  When cgpay posts "claim" with:
  | code  | label |*
  | %code | Pixel |
  Then we reply "unauth" with JSON values:
  | error    |*1
  | bad-code |

Scenario: The claimed token opens no other account
  Given app posts "migrate" with:
  | version | deviceId | actorId | cardCode |*
  | 40206   | devA     | K6VMDCA | ccA      |
  And reply "code" is kept as var "code"
  And cgpay posts "claim" with:
  | code  | label |*
  | %code | Pixel |
  And reply "token" is kept as var "token"
  When cgpay posts "enter" with:
  | token  | account |*
  | %token | .ZPC    |
  Then we reply "forbidden" with JSON values:
  | error  |*1
  | locked |

# Rule: When the store app opened the legacy app itself (Android), it claims by the nonce it made, with no link.

Scenario: The store app claims by its nonce
  Given app posts "migrate" with:
  | version | deviceId | actorId | cardCode | nonce                            |*
  | 40206   | devA     | K6VMDCA | ccA      | 0123456789abcdef0123456789abcdef |
  When cgpay posts "claim" with:
  | nonce                            | label |*
  | 0123456789abcdef0123456789abcdef | Pixel |
  Then we reply "ok" with JSON values:
  | uid  | account |*1
  | .ZPA | .ZPA    |

Scenario: A nonce claims nothing before the legacy app asks
  When cgpay posts "claim" with:
  | nonce                            | label |*
  | 0123456789abcdef0123456789abcdef | Pixel |
  Then we reply "unauth" with JSON values:
  | error    |*1
  | bad-code |

Scenario: Asking to move does not count as using the legacy app
  When app posts "migrate" with:
  | version | deviceId | actorId | cardCode |*
  | 40206   | devA     | K6VMDCA | ccA      |
  Then count "r_boxes" is 0

# Rule: Without the store app, a personal account (or an owner-operated company) opens the live dashboard instead; a cash register cannot.

Scenario: A browser claims the code for the live dashboard
  Given app posts "migrate" with:
  | version | deviceId | actorId | cardCode |*
  | 40206   | devA     | K6VMDCA | ccA      |
  And reply "code" is kept as var "code"
  And cgpay posts "claim" with:
  | code  | web |*
  | %code | 1   |
  And reply "code" is kept as var "enter"
  When cgpay posts "redeem" with:
  | code   |*
  | %enter |
  Then we reply "ok" with JSON values:
  | uid  | account | to        |*1
  | .ZPA | .ZPA    | dashboard |
  And these "app_tokens":
  | uid  | label | onlyAcct |*
  | .ZPA | web   | .ZPA     |

Scenario: A browser cannot claim a cash register's code, which stays good for the store app
  Given app posts "migrate" with:
  | version | deviceId | actorId  | cardCode | payOk |*
  | 40206   | devC     | L6VMDCC0 | ccA2     | scan  |
  And reply "code" is kept as var "code"
  When cgpay posts "claim" with:
  | code  | web |*
  | %code | 1   |
  Then we reply "forbidden" with JSON values:
  | error    |*1
  | register |

  When cgpay posts "claim" with:
  | code  | label |*
  | %code | Pixel |
  Then we reply "ok" with JSON values:
  | account |*1
  | .ZPC    |
