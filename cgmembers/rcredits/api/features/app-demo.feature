Feature: App Demo Sign-in
AS a store reviewer or a prospective member trying the CGPay store app
I WANT to type "demo" and "pass" on its sign-in screen
SO I get a fresh demo account to try the app with, without any card or sign-up
# /cgpay/demo (server-to-server) makes the account and signs in as it. It works on the demo server only.

Setup:
  Given members:
  | uid  | fullName | phone  | email | cc  | flags | pass | city | state |*
  | .ZPA | Abe One  | +20001 | a@    | ccA | ok    | Aa1  | Aton | AL    |

# Rule: On demo each call makes a new account and signs in as it at once (no MFA).

Scenario: A visitor gets a fresh demo account
  Given this server is demo
  When cgpay posts "demo" with:
  | label | deviceKey |*
  | Pixel | key1      |
  Then we reply "ok" with JSON values:
  | token | uid |*1
  | ?     | ?   |
  And count "app_tokens" is 1

Scenario: A second visitor gets a token of their own
  Given this server is demo
  And cgpay posts "demo" with:
  | label | deviceKey |*
  | Pixel | key1      |
  When cgpay posts "demo" with:
  | label | deviceKey |*
  | Pixel | key2      |
  Then we reply "ok" with JSON values:
  | token |*1
  | ?     |
  And count "app_tokens" is 2

# Rule: Anywhere but demo there is nothing to make.

Scenario: A real server refuses
  When cgpay posts "demo" with:
  | label | deviceKey |*
  | Pixel | key1      |
  Then we reply "notfound" with JSON values:
  | error    |*1
  | not-demo |
  And count "app_tokens" is 0

Scenario: A demo account is marked for the purge
  Given this server is demo
  And cgpay posts "demo" with:
  | label | deviceKey |*
  | Pixel | key1      |
  And reply "uid" is kept as var "uid"
  Then account var "uid" is a demo account

# Rule: One address gets at most 20 demo accounts an hour, and all addresses together at most 500 a day.

Scenario: An address that made 20 demo accounts this hour gets no more
  Given this server is demo
  And this address made 20 demo accounts this hour
  When cgpay posts "demo" with:
  | label |*
  | Pixel |
  Then we reply "toomany" with JSON values:
  | error    |*1
  | flooding |
  And count "app_tokens" is 0

Scenario: After 500 demo accounts in a day, nobody gets another
  Given this server is demo
  And 500 demo accounts were made today
  When cgpay posts "demo" with:
  | label |*
  | Pixel |
  Then we reply "toomany" with JSON values:
  | error    |*1
  | flooding |

# Rule: On demo, an account nobody has used for 7 days is deleted, with its sign-ins and transactions; the system accounts, admins and the standard accounts (the store reviewers' among them) stay.

Scenario: Unused demo accounts are purged
  Given this server is demo
  And members:
  | uid  | fullName  | flags    | source         | created | access  |*
  | .ZPB | Bea Two   | ok       |                | %now-9d | %now-9d |
  | .ZZA | Demo Old  | ok       | store app demo | %now-8d | %now-8d |
  | .ZZB | Demo App  | ok       | store app demo | %now-8d | %now-8d |
  | .ZZC | Demo New  | ok       | store app demo | %now-1d | %now-1d |
  | .ZZD | Signup    | ok       |                | %now-8d | %now-8d |
  | .ZZE | Site User | ok       |                | %now-8d | %now-2d |
  | .ZZF | Admin Old | ok,admin |                | %now-8d | %now-8d |
  And these "app_tokens":
  | uid  | tokenHash | label | trusted | created | lastUsed | expires  |*
  | .ZZA | h1        | Pixel | 0       | %now-8d | %now-8d  | %now+80d |
  | .ZZB | h2        | Pixel | 0       | %now-8d | %now-1d  | %now+80d |
  When demo accounts are purged
  Then member ".ZZA" is gone
  And member ".ZZD" is gone
  And these "users":
  | uid  |*
  | .ZPA |
  | .ZPB |
  | .ZZB |
  | .ZZC |
  | .ZZE |
  | .ZZF |
  And count "app_tokens" is 1

Scenario: A purged demo account's transactions go too
  Given this server is demo
  And members:
  | uid  | fullName  | flags | created | access  | balance |*
  | .ZPB | Bea Two   | ok    | %now-9d | %now-9d | 0       |
  | .ZZA | Demo Old  | ok    | %now-9d | %now-9d | 0       |
  | .ZZB | Demo Paid | ok    | %now-9d | %now-9d | 0       |
  And these "txs":
  | eid | xid | created | amount | uid1 | uid2 | agt2 | purpose |*
  |   1 |   1 | %now-8d |     10 | .ZZA | .ZPB | .ZPB | lunch   |
  |   3 |   2 | %now-1d |     20 | .ZZB | .ZPB | .ZPB | dinner  |
  When demo accounts are purged
  Then member ".ZZA" is gone
  And count "txs" is 1
  And balances:
  | uid  | balance |*
  | .ZPB |      20 |
  | .ZZB |     -20 |

Scenario: Nothing is purged anywhere but demo
  Given members:
  | uid  | fullName | flags | created | access  |*
  | .ZZA | Demo Old | ok    | %now-8d | %now-8d |
  When demo accounts are purged
  Then these "users":
  | uid  |*
  | .ZZA |

# Rule: Abe One, the standard accounts' administrator, keeps the published password and card code on a developer's own machine only. Elsewhere they come from the server's config, or are random (the password goes to William).

Scenario: Setting up the standard accounts on demo emails Abe a new password
  Given this server is demo
  When the standard accounts are set up
  Then Abe's new password is emailed to "wspademan@commongood.earth"
  And Abe's card code is not "12345a"

Scenario: The config gives Abe's password and card code
  Given this server is demo
  And the config gives Abe password "Qx7!mmRt2#" and card code "Jk4Tw9ZpQ2"
  When the standard accounts are set up
  Then Abe's password is "Qx7!mmRt2#"
  And Abe's card code is "Jk4Tw9ZpQ2"
  And we do not email anyone

Scenario: The config gives only Abe's card code
  Given this server is demo
  And the config gives Abe password "" and card code "Jk4Tw9ZpQ2"
  When the standard accounts are set up
  Then Abe's new password is emailed to "wspademan@commongood.earth"
  And Abe's card code is "Jk4Tw9ZpQ2"

Scenario: Setting them up on an online test server does not give Abe the published values
  Given this server is online
  When the standard accounts are set up
  Then Abe's password is not "k"
  And Abe's card code is not "12345a"

Scenario: On a developer's own machine Abe keeps the published values
  When the standard accounts are set up
  Then Abe's password is "k"
  And Abe's card code is "12345a"
