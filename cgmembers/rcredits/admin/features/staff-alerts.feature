Feature: Staff Alerts page
AS a staff member
I WANT to see the open staff alerts and dismiss the ones I have dealt with
SO I know which problems are still happening.

Setup:
  Given members:
  | uid  | fullName | address | city | state | zip   | email | flags    |*
  | .ZZB | Bea Two  | 2 B St. | Bton | MA    | 02000 | b@    | ok,admin |
  And these "admins":
  | uid  | vKeyE     | can |*
  | .ZZB | DEV_VKEYE |     |
  And member ".ZZB" scans admin card "DEV_VKEYPW"
  And these "staff_alerts":
  | id | hash | email          | message          | first | last  | count |*
  | 1  | h1   | %R_ADMIN_EMAIL | Disk almost full | %now  | %now  | 3     |
  | 2  | h2   | %R_ADMIN_EMAIL | Backup failed    | %now  | %now  | 1     |

Scenario: Staff see the open alerts
  When member ".ZZB" visits page "sadmin/staff-alerts"
  Then we show "Staff Alerts" with:
  | Alert            | To             | Seen |
  | Disk almost full | %R_ADMIN_EMAIL | 3    |
  | Backup failed    | %R_ADMIN_EMAIL | 1    |

Scenario: Staff dismiss an alert
  When member ".ZZB" completes form "sadmin/staff-alerts" with values:
  | dismiss |*
  | 1       |
  Then we say "status": "Alerts dismissed: 1"
  And these "staff_alerts":
  | id | message       |*
  | 2  | Backup failed |
  And count "staff_alerts" is 1

