Feature: Local config
AS the team running two sites on one config.json (beta shares main's)
I WANT a site's own local config file to change any setting of the shared config.json for that site alone
SO beta can differ from main (for example a pay host for the dashboard) without touching main's settings.

# Rule: each top-level key in the local file replaces the same key in config.json; the others stay

Scenario: A local file changes some settings
  Given config file "shared" has:
  | stage | cgpayUrl | baseUrl | postmarkKey |*
  | main  |          |         | pk1         |
  And config file "local" has:
  | cgpayUrl                   | newKey |*
  | https://pay.beta.example.x | v2     |
  When the config is read from "shared" and "local"
  Then read config "cgpayUrl" is "https://pay.beta.example.x"
  And read config "newKey" is "v2"
  And read config "postmarkKey" is "pk1"
  And read config "stage" is "main"

Scenario: Without a local file the shared config is used as it is
  Given config file "shared" has:
  | stage | cgpayUrl |*
  | main  |          |
  And there is no config file "local"
  When the config is read from "shared" and "local"
  Then read config "cgpayUrl" is ""
  And read config "stage" is "main"

# Rule: the local file may not change the stage, and a broken local file stops the site instead of being ignored

Scenario: A local file that changes the stage is refused
  Given config file "shared" has:
  | stage | cgpayUrl |*
  | main  |          |
  And config file "local" has:
  | stage | cgpayUrl                   |*
  | test  | https://pay.beta.example.x |
  When the config is read from "shared" and "local"
  Then the config is refused with "may not change the stage"

Scenario: A local file that is not valid JSON is refused
  Given config file "shared" has:
  | stage | cgpayUrl |*
  | main  |          |
  And config file "local" is "{cgpayUrl: oops"
  When the config is read from "shared" and "local"
  Then the config is refused with "not valid JSON"

Scenario: A local file that cannot be read is refused
  Given config file "shared" has:
  | stage | cgpayUrl |*
  | main  |          |
  And config file "local" cannot be read
  When the config is read from "shared" and "local"
  Then the config is refused with "cannot be read"
