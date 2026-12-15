Feature: CGPay admin dashboard
AS a regional administrator
I WANT node's admin dashboard to show counts and lists of the accounts
SO I can see how Common Good is doing without leaving the new site.

Setup:
  Given members:
  | uid  | fullName  | flags                     | coFlags   |*
  | .ZPA | Abe One   | member,ok,confirmed,admin |           |
  | .ZPB | Bea Two   | member,ok,confirmed,admin |           |
  | .ZPC | Citre     | member,ok,confirmed,co    | sponsored |
  | .ZPD | Dee Four  | member                    |           |
  | .ZPE | Eli Five  | member,ok,confirmed,admin |           |
  | .ZPF | Flo Six   | member,ok,confirmed       |           |
  And member ".ZPA" has admin permissions: "region seeAccts"
  And member ".ZPB" has admin permissions: "seeAccts"
  And member ".ZPE" has admin permissions: "region"
  And session "abe" belongs to member ".ZPA"
  And session "bea" belongs to member ".ZPB"
  And session "eli" belongs to member ".ZPE"
  And session "flo" belongs to member ".ZPF"

# Rule: only a regional admin who may see accounts gets the dashboard's data, judged by the person signed in

Scenario: A regional admin gets the overview counts
  Given these "txs":
  | xid | uid1 | uid2 | amt | for  | type     | created   |*
  | 1   | .ZPA | .ZPC | 10  | food | %E_PRIME | %now-2d   |
  | 2   | .ZPF | .ZPC | 20  | rent | %E_PRIME | %now-40d  |
  And these "grants":
  | id | uid  | amount | created  | by    | received |*
  | 1  | .ZPC | 100    | %now-5d  | check |          |
  | 2  | .ZPC | 300    | %now-9d  | check | %now-1d  |
  When cgpay posts "admin-overview" with:
  | ssid |*
  | abe  |
  Then we reply "ok" with JSON values:
  | members                   | sponsees    | transactions  | grants             |*1
  | {"total":5,"active":4}    | {"total":1} | {"last30d":1} | {"pendingCount":1} |

Scenario: Admins without both permissions, and others, are refused
  When cgpay posts "admin-overview" with:
  | ssid |*
  | bea  |
  Then we reply "forbidden" with JSON values:
  | error       |*1
  | not-allowed |

  When cgpay posts "admin-members" with:
  | ssid |*
  | eli  |
  Then we reply "forbidden" with JSON values:
  | error       |*1
  | not-allowed |

  When cgpay posts "admin-sponsees" with:
  | ssid |*
  | flo  |
  Then we reply "forbidden" with JSON values:
  | error       |*1
  | not-allowed |

Scenario: The person signed in counts, not the account they act for
  Given session "flo" acts for member ".ZPA"
  When cgpay posts "admin-members" with:
  | ssid |*
  | flo  |
  Then we reply "forbidden" with JSON values:
  | error       |*1
  | not-allowed |

  Given session "abe" acts for member ".ZPF"
  When cgpay posts "admin-overview" with:
  | ssid |*
  | abe  |
  Then we reply "ok" with JSON values:
  | sponsees    |*1
  | {"total":1} |

Scenario: A call without a live session is refused
  When cgpay posts "admin-overview" with:
  | ssid   |*
  | nosuch |
  Then we reply "unauth" with JSON values:
  | error       |*1
  | bad-session |

  When cgpay posts "admin-members" with:
  | limit |*
  | 5     |
  Then we reply "unauth" with JSON values:
  | error       |*1
  | bad-session |

# Rule: the lists come a page at a time

Scenario: A regional admin pages through the members
  When cgpay posts "admin-members" with:
  | ssid | limit | offset |*
  | abe  | 2     | 0      |
  Then we reply "ok" with JSON values:
  | total | limit | offset |*1
  | 5     | 2     | 0      |
  And reply list "items" is:
  | name    | active |*
  | Abe One | true   |
  | Bea Two | true   |

  When cgpay posts "admin-members" with:
  | ssid | limit | offset |*
  | abe  | 2     | 2      |
  Then reply list "items" is:
  | name     | active |*
  | Dee Four | false  |
  | Eli Five | true   |

Scenario: A regional admin searches the members by name
  When cgpay posts "admin-members" with:
  | ssid | q   |*
  | abe  | fOU |
  Then we reply "ok" with JSON values:
  | total | limit | offset |*1
  | 1     | 25    | 0      |
  And reply list "items" is:
  | name     |*
  | Dee Four |

Scenario: Page sizes stay within bounds
  When cgpay posts "admin-members" with:
  | ssid | limit | offset |*
  | abe  | 500   | -3     |
  Then we reply "ok" with JSON values:
  | total | limit | offset |*1
  | 5     | 100   | 0      |

  When cgpay posts "admin-members" with:
  | ssid | limit | offset |*
  | abe  | x     | y      |
  Then we reply "ok" with JSON values:
  | total | limit | offset |*1
  | 5     | 25    | 0      |

Scenario: A regional admin gets the sponsored accounts with their grant totals
  Given these "grants":
  | id | uid  | amount | created  | by    | received |*
  | 1  | .ZPC | 100    | %now-5d  | check |          |
  | 2  | .ZPC | 300    | %now-9d  | check | %now-1d  |
  When cgpay posts "admin-sponsees" with:
  | ssid |*
  | abe  |
  Then we reply "ok" with JSON values:
  | total | limit | offset |*1
  | 1     | 25    | 0      |
  And reply list "items" is:
  | name  | expectedGrantsTotal | receivedGrantsTotal |*
  | Citre | 100                 | 300                 |
