Feature: Test
AS a developer
I WANT to put test data on the server and see it
SO I can set initial hypotheses and check expected results.

Setup:

Scenario: The app asks to initialize the test data
  When test op "initialize" with: ""
  Then members:
  | uid  | fullName | flags                                      | city |*
  | .ZPA | Abe One  | member,confirmed,ok,carded,ided,debt,admin | Aton |
  | .ZPB | Bea Two  | member,confirmed,ok,carded,ided,debt       | Bton |
  | .ZPC | Citre    | member,confirmed,ok,carded,ided,debt,co    | Cton |
  | .ZPD | Dee Four | member,confirmed,ok,carded,ided,debt       | Dton |
  And these "u_relations":
  | main | agent | num | permission |*
  | .ZPC | .ZPB  |   1 | manage     |
  | .ZPG | .ZPF  |   1 | manage     |
  And member ".ZPA" has "card" steps done: "all"
  And count "txs" is 0
  And we reply "ok" with JSON: "?"

Scenario: The app asks to initialize the test data when there are previous transactions
# without touching other data on the server
  Given members:
  | uid  | fullName | flags                                      | city |*
  | .ZPA | Abe One  | member,confirmed,ok,carded,ided,debt,admin | Aton |
  | .ZPI | Ida Nine | member,confirmed,ok,carded,ided,debt       | Iton |
  | .ZZA | Zeta1    | member,confirmed,ok,carded,ided,debt,co    | Zton |
  | .ZZZ | Zeta2    | member,confirmed,ok,carded,ided,debt       | Zton |
  And these "txs":
  | uid1 | uid2 | amount | created |*
  | .ZPA | .ZPI | 12     | %now-1d |
  | .ZZA | .ZZZ | 999    | %now-1d |
  | .ZPI | .ZPA | 93     | %now-1d |
  Then count "txs" is 3

  When test op "initialize" with: ""
  Then count "txs" is 1
  And these "txs":
  | uid1 | uid2 | amount | created |*
  | .ZZA | .ZZZ | 999    | %now-1d |

Scenario: The app asks us for transaction data
  Given members:
  | uid  | fullName | flags                                      | city |*
  | .ZPA | Abe One  | member,confirmed,ok,carded,ided,debt,admin | Aton |
  | .ZPI | Ida Nine | member,confirmed,ok,carded,ided,debt       | Iton |
  | .ZZA | Zeta1    | member,confirmed,ok,carded,ided,debt,co    | Zton |
  | .ZZZ | Zeta2    | member,confirmed,ok,carded,ided,debt       | Zton |
  And these "txs":
  | xid | uid1 | uid2 | amount | created |*
  | 1   | .ZPA | .ZPI | 12     | %now-1d |
  | 2   | .ZZA | .ZZZ | 999    | %now-1d |
  | 3   | .ZPI | .ZPA | 93     | %now-1d |
  When test op "rows" with:
  | fieldList | table |*
  | *         | txs   |
  Then we reply "ok" with JSON values:
  | xid | uid1 | uid2 | amt | created |*
  | 1   | .ZPA | .ZPI | 12  | %now-1d |
  | 3   | .ZPI | .ZPA | 93  | %now-1d |

Scenario: The app asks us for the store app's sign-in tokens
  Given members:
  | uid  | fullName | flags                                |*
  | .ZPA | Abe One  | member,confirmed,ok,carded,ided,debt |
  | .ZZA | Zeta1    | member,confirmed,ok,carded,ided,debt |
  And these "app_tokens":
  | uid  | tokenHash | label | trusted | created | lastUsed | expires  |*
  | .ZPA | h1        | Pixel | 1       | %now-1d | %now-1d  | %now+30d |
  | .ZZA | h2        | Other | 0       | %now-1d | %now-1d  | %now+30d |
  When test op "rows" with:
  | fieldList | table      |*
  | *         | app_tokens |
  Then we reply "ok" with JSON values:
  | uid  | label | trusted |*
  | .ZPA | Pixel | 1       |

Scenario: The app asks for the accounts made by signing up
  Given members:
  | uid  | fullName | email | flags |*
  | .AAA | Zee Ant  | z@    |       |
  | .AAC | Zee Co   | c@    | co    |
  | .ZZA | Zeta1    | y@    | ok    |
  When test op "signups" with: ""
  Then we reply "ok" with JSON values:
  | qid    | fullName | email         | steps  |*
  | NEWAAA | Zee Ant  | z@example.com | signup |

Scenario: The app asks to delete the accounts made by signing up
  Given members:
  | uid  | fullName | email | flags |*
  | .AAA | Zee Ant  | z@    |       |
  | .AAC | Zee Co   | c@    | co    |
  When test op "clearSignups" with: ""
  Then we reply "ok"
  And members have:
  | uid  | fullName |*
  | .AAC | Zee Co   |

  When test op "signups" with: ""
  Then we reply "ok" with JSON: "[]"
