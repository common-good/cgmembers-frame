Feature: Staff Alerts
AS a staff member
I WANT each problem emailed once, with repeats counted and listed once a day
SO I am told about every problem without getting the same email every few minutes.

Setup:
  Given members:
  | uid  | fullName | address | city       | state | zip   | flags |*
  | .ZPA | Abe One  | 1 A St. | Greenfield | MA    | 01301 | ok    |
  And these "people":
  | pid | fullName | address | city       | state | zip   |*
  | 1   | Dot Four | 4 D St. | Greenfield | MA    | 01301 |
  | 2   | Eve Five | 5 E St. | Nowhere    | MA    | 01999 |

Scenario: A repeating alert is emailed only the first time
  When staff are alerted "Disk almost full" "3" times
  Then we email staff "Disk almost full" "1" times
  And these "staff_alerts":
  | message          | email          | count |*
  | Disk almost full | %SUPPORT_EMAIL | 3     |

Scenario: A cron task that keeps failing is emailed only the first time
  When cron task "oneAcct" for member ".ZPA" fails with "Duplicate entry in SELECT %now-10n AS deleted"
  And cron task "oneAcct" for member ".ZPA" fails with "Duplicate entry in SELECT %now-5n AS deleted"
  And cron task "oneAcct" for member ".ZPA" fails with "Duplicate entry in SELECT %now AS deleted"
  Then we email staff "cron task failed: oneAcct" "1" times
  And these "staff_alerts":
  | message                   | email       | count |*
  | cron task failed: oneAcct | %TECH_EMAIL | 3     |

Scenario: Cron tasks that fail differently are each emailed
  When cron task "oneAcct" for member ".ZPA" fails with "Duplicate entry"
  And cron task "oneAcct" for member ".ZPA" fails with "Unknown column"
  Then we email staff "cron task failed: oneAcct" "2" times

Scenario: Different alerts are each emailed
  When staff are alerted "Disk almost full" "2" times
  And staff are alerted "Backup failed" "2" times
  Then we email staff "Disk almost full" "1" times
  And we email staff "Backup failed" "1" times
  And count "staff_alerts" is 2

Scenario: An alert that went quiet is emailed again when it returns
  Given staff are alerted "Disk almost full" "2" times
  And staff alerts were last seen "3" days ago
  When staff are alerted "Disk almost full" "1" times
  Then we email staff "Disk almost full" "2" times
  And these "staff_alerts":
  | message          | count |*
  | Disk almost full | 1     |

Scenario: Staff get one daily list of the alerts still repeating
  Given staff are alerted "Disk almost full" "4" times
  And staff are alerted "Backup failed" "1" times
  When cron runs "everyDay"
  Then the daily staff list says "Disk almost full<br>(seen 4 times"
  And the daily staff list does not say "Backup failed"

Scenario: The daily run forgets alerts that went quiet
  Given staff are alerted "Disk almost full" "4" times
  And staff alerts were last seen "3" days ago
  When cron runs "everyDay"
  Then not these "staff_alerts":
  | message          |*
  | Disk almost full |
  And we do not tell admin "Staff alerts still repeating"

Scenario: An address that cannot be geocoded is tried once until it changes
  When cron runs "periodic"
  Then we tell tech "setLocus returned no match in people record 2" with subs: ""
  And we email staff "setLocus returned no match in people record 2" "1" times
  And these "people":
  | pid | latitude  | longitude |*
  | 1   | %GFLD_LAT | %GFLD_LON |
  When cron runs "periodic"
  Then these "staff_alerts":
  | message                                       | count |*
  | setLocus returned no match in people record 2 | 1     |
  When the city of person "2" is "Greenfield"
  And cron runs "periodic"
  Then these "people":
  | pid | latitude  | longitude |*
  | 2   | %GFLD_LAT | %GFLD_LON |

Scenario: An alert about a member goes to support and to the member's community admin
  Given community email for member ".ZPA" is "rep@example.com"
  When staff are alerted "Abe asks to close the account" about member ".ZPA"
  Then we tell admin "Abe asks to close the account" with subs: ""
  And we tell ".ZPA" CO "Abe asks to close the account" with subs: ""
  And we email staff "Abe asks to close the account" "2" times
  And these "staff_alerts":
  | message                       | email           |*
  | Abe asks to close the account | %SUPPORT_EMAIL  |
  | Abe asks to close the account | rep@example.com |

Scenario: An alert about a member goes only to support when the community has no admin address of its own
  Given community email for member ".ZPA" is "%R_ADMIN_EMAIL"
  When staff are alerted "Abe asks to close the account" about member ".ZPA"
  Then we tell admin "Abe asks to close the account" with subs: ""
  And we email staff "Abe asks to close the account" "1" times

Scenario: A technical alert goes only to the tech team
  Given community email for member ".ZPA" is "rep@example.com"
  When tech is alerted "Card update failed" about member ".ZPA"
  Then we tell tech "Card update failed" with subs: ""
  And we email staff "Card update failed" "1" times
  And these "staff_alerts":
  | message            | email       | count |*
  | Card update failed | %TECH_EMAIL | 1     |
