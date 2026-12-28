Feature: New server
AS a system administrator
I WANT a new server to start with the same basic accounts as the tests, and no online server ever to lose its accounts
SO I can set up a community server without risk to the others

Setup:
  Given members:
  | uid  | fullName | flags              |*
  | .ZZA | Abe One  | ok,confirmed,admin |
  And these "admins":
  | uid  | vKeyE     | can  |*
  | .ZZA | DEV_VKEYE | code |
  And members have:
  | uid  | flags |*
  | ctty | ok,co |

# Rule: the basic accounts are always made from scratch, with the community running (with its community down, no account can pay or invoice Common Good)

Scenario: On a developer's machine the basic accounts are made from scratch
  When the basic accounts are set up again
  Then members have:
  | uid  | flags    |*
  | ctty | ok,up,co |
  And the basic accounts are the only ones
  And the system administrator's password is "k"

Scenario: A new online server gets the same accounts, but no test accounts, and its admin password by email
  Given this server is online
  And this server has no accounts
  When someone first visits this server
  Then members have:
  | uid  | flags    |*
  | ctty | ok,up,co |
  And the basic accounts are the only ones
  And the system administrator's new password is emailed to "wspademan@commongood.earth"

Scenario: A new online server that sends no email keeps the admin password in a private file
  Given this server is online
  And this server sends no email
  And this server has no accounts
  When someone first visits this server
  Then the basic accounts are the only ones
  And the system administrator's new password is in a private file
  And we do not email anyone

Scenario: A developer's new database gets the test accounts too
  Given this server has no accounts
  When someone first visits this server
  Then members have:
  | uid  | fullName |*
  | .ZPA | Abe One  |
  | .ZPC | Citre    |
  | .ZPI | Ida Nine |
  And the system administrator's password is "k"

# Rule: an online server that has accounts keeps them all, unchanged

Scenario: Setting up the basic accounts changes nothing on an online server with accounts
  Given this server is online
  When the basic accounts are set up again
  Then no account has changed
  And we do not email anyone

Scenario: An admin tries to remove test data on an online server
  Given this server is online
  When member ".ZZA" visits page "sadmin/util/remove-test-data"
  Then we say "error": "Test data can be removed only on a developer's own machine. Nothing was changed."
  And no account has changed

# Rule: the stage, the folder of the site and the request must all say it is a developer's machine

Scenario: Only a developer's own database may be wiped
  Then the database may be wiped as follows:
  | stage   | folder  | ip        | host                     | proxied | wipe |*
  | dev     |         | 127.0.0.1 | localhost                |         | yes  |
  | test    |         | ::1       | localhost:8000           |         | yes  |
  | dev     | dev     | 127.0.0.1 | localhost                |         | no   |
  | test    | test    | 127.0.0.1 | localhost                |         | no   |
  | dev     |         | 192.0.2.1 | localhost                |         | no   |
  | dev     |         | 127.0.0.1 | dev.example.com          |         | no   |
  | dev     |         | 127.0.0.1 | localhost.example.com    |         | no   |
  | dev     |         | 127.0.0.1 | localhost                | yes     | no   |
  | dev     |         |           |                          |         | no   |
  | staging |         | 127.0.0.1 | localhost                |         | no   |
  | demo    |         | 127.0.0.1 | localhost                |         | no   |
  | main    |         | 127.0.0.1 | localhost                |         | no   |
