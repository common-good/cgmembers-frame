Feature: Made-up voting history
AS a developer or an administrator trying out a test server
I WANT past votes, and one that is open, for the standard test accounts
SO I can see the results and the vote managers' pages without staging every vote by hand

Setup:
  Given the test accounts are made
  And these "r_events":
  | id | ctty        | type | event     | details | start | end    |*
  | 1  | %DEMO_CTTY  | V    | Real Vote | By hand | %now  | %now+9d |
  And these "r_questions":
  | id | event | type | text |*
  | 1  | 1     | Y    | Ok?  |
  And these "r_options":
  | id | question |*
  | 1  | 1        |
  And these "r_ballots":
  | id | question | voter | proxy |*
  | 1  | 1        | .ZPB  | .ZPB  |

# Rule: the history is made in one go, and the test accounts can vote

Scenario: An admin makes up a voting history
  When someone makes up a voting history
  Then count "r_events" is 7
  And count "r_questions" is 12
  And these "r_events":
  | ctty       | type | event                |*
  | %DEMO_CTTY | V    | Community Fund Vote  |
  | %DEMO_CTTY | P    | Call for Proposals   |
  | %DEMO_CTTY | V    | Plans for Next Year  |
  And these "r_proxies":
  | person | proxy | priority |*
  | .ZPD   | .ZPB  | 1        |
  | .ZPD   | .ZPE  | 2        |
  And the node app is asked to cast 41 ballots

# Rule: making it again replaces only what it made before

Scenario: An admin makes up the history again
  Given these "r_proxies":
  | person | proxy | priority |*
  | .ZPH   | .ZPE  | 1        |
  When someone makes up a voting history
  And someone makes up a voting history
  Then count "r_events" is 7
  And count "r_questions" is 12
  And count "r_ballots" is 1
  And count "r_proxies" is 5
  And these "r_events":
  | id | event     | details |*
  | 1  | Real Vote | By hand |
