Feature: Anonymize
AS a Developer
I WANT a copy of the production database with nothing personal in it
SO we can test on realistic data without risk to any member

Setup:
  Given members:
  | uid  | fullName       | flags              | email         | phone        | city     | state | zip   | federalId | dob      | notes            | risks   | lastip    | source      |*
  | .ZZA | Abigail Zimmer | ok,confirmed,admin | az@real.org   | +14135550101 | Ashfield | MA    | 01330 | 123456789 | 1/2/1980 | Abigail is ill   | hasBank | 192.0.2.7 | Bea Quimby  |
  | .ZZB | Bea Quimby     | ok,confirmed,mfa   | bq@real.org   | +14135550102 | Montague | MA    | 01351 | 123456780 | 1/3/1981 | owes Abigail     |         | 192.0.2.8 | a friend    |
  | .ZZC | Corner Bakery  | ok,confirmed,co    | shop@real.org | +14135550103 | Montague | MA    | 01351 | 123456781 |          | run by Bea       |         |           | walk-in     |
  And these "admins":
  | uid  | vKeyE     | can  |*
  | .ZZA | DEV_VKEYE | code |
  And these "u_company":
  | uid  | website        | contact    | description               | gross  | employees |*
  | .ZZC | bakery.example | Bea Quimby | Corner Bakery, since 1999 | 123456 | 4         |
  And these "u_photo":
  | uid  | photo |*
  | .ZZA | Apic  |
  And these "u_relations":
  | reid | main | other | permission | code    |*
  | 5    | .ZZC | .ZZB  | manage     | CUST-77 |
  And these "people":
  | pid | fullName    | address  | city     | state | zip   | email       | phone        | notes        | stripeCid |*
  | 1   | Carl Donner | 3 Elm St | Montague | MA    | 01351 | cd@real.org | +14135550104 | knows Bea Q. | cus_real1 |
  And these "txs":
  | xid | uid1 | uid2 | amt | eid | for1                | for2                | type     |*
  | 1   | .ZZA | .ZZC | 10  | 1   | cake for Bea Quimby | cake for Bea Quimby | %E_PRIME |
  | 2   | .ZZB | cgf  | 5   | 3   | donation            | donation            | %E_PRIME |
  And these "txs2":
  | txid | xid | payee | amount | bankAccount       | pid |*
  | 4    | 1   | .ZZA  | 200    | USkk2116724761111 |     |
  | 5    | 2   | .ZZC  | 100    | USkk2116724762222 | 1   |
  And these "tx_requests":
  | nvid | amount | payer | payee | purpose                 |*
  | 7    | 123    | .ZZA  | .ZZC  | party at Bea Quimby's   |
  And these "tx_timed":
  | id | action | from  | to  | amount | purpose  | payerType   | payer | payeeType    | payee | period | stripeId |*
  | 9  | pay    | .ZZB  | cgf | 3      | donation | %REF_PERSON | 1     | %REF_ACCOUNT | cgf   | month  | cus_real |
  And these "r_notices":
  | msgid | uid  | message                 |*
  | 1     | .ZZC | Bea Quimby paid you $10 |

# Rule: nothing personal is left, whoever or whatever it was about

Scenario: A copy of the production database is anonymized
  When the database is anonymized
  Then no problems are found
  And no text in the database contains any of:
  | text       |*
  | Abigail    |
  | Zimmer     |
  | Quimby     |
  | Bakery     |
  | Donner     |
  | real.org   |
  | bakery.ex  |
  | 4135550    |
  | 3 Elm St   |
  | CUST-77    |
  | cus_real   |
  | 192.0.2    |
  | 211672476  |
  | walk-in    |
  And account secrets are all made up
  And count "u_photo" is 0
  And count "x_photo" is 0
  And count "r_notices" is 0

Scenario: What makes the copy useful is kept
  When the database is anonymized
  Then these "txs":
  | xid | uid1 | uid2 | amt | type     |*
  | 1   | .ZZA | .ZZC | 10  | %E_PRIME |
  | 2   | .ZZB | cgf  | 5   | %E_PRIME |
  And these "txs":
  | xid | for1     | for2     |*
  | 2   | donation | donation |
  And balances:
  | uid  | balance |*
  | .ZZA | -10     |
  | .ZZB | -5      |
  | .ZZC | 10      |
  And these "tx_timed":
  | id | action | amount | purpose  | period | stripeId |*
  | 9  | pay    | 3      | donation | month  |          |
  And member ".ZZA" has a zip code that starts with "013"
  And members have:
  | uid  | fullName           |*
  | cgf  | %PROJECT           |

# Rule: administrators keep their permissions, but not production's keys, and nobody keeps a real password

Scenario: Staff sign in to the copy
  When the database is anonymized
  Then member ".ZZA" has admin permission "code"
  And count of admins with a key is 0
  And member ".ZZA" can sign in with password "k"
  And member ".ZZB" can sign in with password "k"
  And member ".ZZB" needs no code to sign in

Scenario: Administrators on staging get the private password in its config
  Given this server is staging
  And the config gives administrators password "Qx7!mmRt2#"
  When the database is anonymized
  Then no problems are found
  And member ".ZZA" has admin permission "code"
  And member ".ZZA" can sign in with password "Qx7!mmRt2#"
  And member ".ZZB" can sign in with password "k"

Scenario: Staging has no private password for administrators
  Given this server is staging
  When the database is anonymized
  Then the only problem is "Set testAdminPass in this site's config first: administrators keep their permissions, so they need a private password."
  And members have:
  | uid  | fullName       |*
  | .ZZA | Abigail Zimmer |

Scenario: Someone on record has the same name as Common Good
  Given these "people":
  | pid | fullName                          |*
  | 2   | Common Good                       |
  | 3   | Society to Benefit Everyone, Inc. |
  When the database is anonymized
  Then no problems are found
  And members have:
  | uid | fullName    |*
  | cgf | Common Good |
  And count "people" is 3
  And no text in the database contains any of:
  | text   |*
  | Donner |

# Rule: anything the code does not know is removed

Scenario: Every table and text field is in a list
  Then every text field in the database is in an anonymizing list

Scenario: The database has a table and a field nobody listed
  Given a table and a field nobody listed, holding "Bea Quimby"
  When the database is anonymized
  Then no problems are found
  And the table and field nobody listed are empty

# Rule: only staging or a developer's own database can be anonymized

Scenario: Someone tries to anonymize an online server
  Given this server is online
  When the database is anonymized
  Then the only problem is "Only the staging site or a developer's own database may be anonymized."
  And members have:
  | uid  | fullName       |*
  | .ZZA | Abigail Zimmer |
  And these "txs":
  | xid | for1                | for2                |*
  | 1   | cake for Bea Quimby | cake for Bea Quimby |

Scenario: The check finds personal data that was left
  When the database is anonymized
  And person 1 is named "Real Person Left"
  Then checking for "Real Person Left" finds: "people.fullName has a real name (real person left)"

Scenario: The check finds a company name that ends in a period
  When the database is anonymized
  And person 1 is named "Real Widgets, Inc."
  Then checking for "Real Widgets, Inc." finds: "people.fullName has a real name (real widgets, inc.)"
