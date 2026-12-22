Feature: Activate
AS a regional administrator
I WANT to activate (or deactivate) a Common Good account
SO the new member can participate (or stop participating)

Setup:
  Given members:
  | uid  | fullName | address | city | state | zip | email | flags                   | minimum | federalId | dob      |*
  | .ZZA | Abe One  | 1 A St. | Aton | MA    | 01000      | a@    | ok,admin         |     100 | 111111111 | %now-30y |
  | .ZZB | Bea Two  | 2 B St. | Bton | MA    | 02000      | b@    | ok               |     200 | 222222222 | %now-30y |
  | .ZZD | Dee Four | 4 D St. | Dton | MA    | 04000      | d@    | member,confirmed |     400 | 444444444 | %now-19y |
  And these "admins":
  | uid  | vKeyE     | can                                   |*
  | .ZZA | DEV_VKEYE | v,seeAccts,manageAccts,activate,panel |
  And these "u_relations":
  | main | agent | num | permission |*
  | .ZZD | .ZZA  |   1 | manage     |
# relationship is here only so we can identify which account admin is managing

Scenario: Admin activates an account
  Given member ".ZZD" has no photo ID recorded
  And member ".ZZA" scans admin card "DEV_VKEYPW"
  When member "D:A" completes form "sadmin/summary" with values:
  | mediaConx | active | helper  | federalId  | adminable        | tickle | dob      |*
  |         1 |      1 | Bea Two | %R_ON_FILE | member,confirmed |        | %mdy-19y |
  Then members:
  | uid  | flags                        | helper |*
  | .ZZD | member,confirmed,ok,underage |   .ZZB |
  And we message "approved|suggest completion" to member ".ZZD" with subs:
  | youName  | inviterName | otherName |*
  | Dee Four | Bea Two     |           |
  
Scenario: Admin activates an account that manages a company set up while it waited
  Given members have:
  | uid  | flags            |*
  | .ZZD | member,confirmed |
  And members:
  | uid  | fullName | email | flags               | helper |*
  | .ZZC | Our Pub  | c@    | co,member,confirmed | .ZZD   |
  | .ZZE | Eve Pub  | e@    | co,confirmed        | .ZZD   |
  And these "u_relations":
  | main | agent | num | permission |*
  | .ZZC | .ZZD  |   1 | manage     |
  | .ZZE | .ZZD  |   1 | manage     |
  And member ".ZZD" has no photo ID recorded
  And member ".ZZA" scans admin card "DEV_VKEYPW"
  When member "D:A" completes form "sadmin/summary" with values:
  | mediaConx | active | helper  | federalId  | adminable        | tickle | dob      |*
  |         1 |      1 | Bea Two | %R_ON_FILE | member,confirmed |        | %mdy-19y |
  Then members:
  | uid  | flags                        |*
  | .ZZD | member,confirmed,ok,underage |
  | .ZZC | co,member,confirmed,ok,ided  |
  | .ZZE | co,confirmed,ided            |
  # Our Pub finished its setup steps, Eve Pub did not (it is not yet a member)

Scenario: Admin activates an account unconfirmed
  Given member ".ZZD" has no photo ID recorded
  And member ".ZZA" scans admin card "DEV_VKEYPW"
  And members have:
  | uid  | flags  |*
  | .ZZD | member |
  When member "D:A" completes form "sadmin/summary" with values:
  | mediaConx | active | helper | federalId  | adminable | tickle | dob      |*
  |         1 |      1 | admin  | %R_ON_FILE | member    |        | %mdy-19y |
  Then members:
  | uid  | flags              | helper |*
  | .ZZD | member,ok,underage |      1 |
  And we message "approved|suggest completion" to member ".ZZD" with subs:
  | youName  | inviterName          | otherName |*
  | Dee Four | System Administrator |           |

Scenario: Admin activates an account that still has the placeholder legal name
  Given member ".ZZD" has no photo ID recorded
  And member ".ZZA" scans admin card "DEV_VKEYPW"
  And members have:
  | uid  | legalName |*
  | .ZZD | *         |
  When member "D:A" completes form "sadmin/summary" with values:
  | mediaConx | active | helper  | federalId  | adminable        | tickle | dob      |*
  |         1 |      1 | Bea Two | %R_ON_FILE | member,confirmed |        | %mdy-19y |
  Then members:
  | uid  | legalName | flags                        |*
  | .ZZD | Dee Four  | member,confirmed,ok,underage |

Scenario: Admin deactivates an account
  Given members have:
  | uid  | flags          | activated |*
  | .ZZB | ok,member,ided | %now-3m   |
  # (tests add the ided bit by default when creating an active account)
  When member "B:A" completes form "sadmin/summary" with values:
  | active | federalId  | adminable | tickle |*
  |        | %R_ON_FILE | member    |        |
  Then members:
  | uid  | flags       | activated |*
  | .ZZB | member,ided | %now-3m   |
  
Scenario: Admin tries to deactivate an account with a non-zero balance
  Given members have:
  | uid  | flags          | activated | balance |*
  | .ZZB | ok,member,ided | %now-3m   | 2       |
  # (tests add the ided bit by default when creating an active account)
  When member "B:A" completes form "sadmin/summary" with values:
  | active | federalId  | adminable | tickle |*
  |        | %R_ON_FILE | member    |        |
  Then members:
  | uid  | flags          | activated |*
  | .ZZB | ok,member,ided | %now-3m   |
  And we say "error": "no deactivate"
