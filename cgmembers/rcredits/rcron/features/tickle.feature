Feature: Tickle
AS a member
I WANT to be reminded of things to do, when it's time,
SO I don't get forgotten and miss out on stuff.

Setup:
  Given members:
  | uid  | fullName | email | flags   | access    | floor | phone        | signed  |*
  | .ZZA | Abe One  | a@    |         | %today-1d |     0 | +14132530001 | 0       |
  | .ZZB | Bea Two  | b@    |         | %today-2d |     0 | +14132530002 | 0       |
  | .ZZD | Dee Four | d@    |         | %today-9d |     0 | +14132530004 | 0       |
  | .ZZE | Eve Five | e@    | ok      | %today-3m |     0 | +14132530005 | %now-5d |
  | .ZZF | Flo Six  | f@    | ok      | %today-3m |     0 | +14132530006 | %now-6d |

# Rule: someone who stops partway through signup is reminded twice, 2 and 7 days after their last visit, with a link to go on.

Scenario: A newbie stopped two days ago
  Given member ".ZZB" has done step "signup agree"
  When cron runs "tickle"
  Then we notice "finish setup|one more reminder" to member ".ZZB" with subs:
  | step                 |*
  | Verify your identity |
  And member ".ZZB" has a notice linking to "settings/step-done"

Scenario: A company's setup stopped a week ago
  Given members:
  | uid  | fullName | email | flags | access    |*
  | .ZZC | Our Pub  | c@    | co    | %today-7d |
  And member ".ZZC" has done step "signup"
  When cron runs "tickle"
  Then we notice "finish setup|co nonpass|reminder last" to member ".ZZC" with subs:
  | step                      |*
  | Connect your bank account |

Scenario: Newbies get no reminder on other days
  Given members have:
  | uid  | access     |*
  | .ZZA | %today-1d  |
  | .ZZB | %today-4d  |
  | .ZZD | %today-14d |
  And member ".ZZA" has done step "signup agree"
  And member ".ZZB" has done step "signup agree"
  And member ".ZZD" has done step "signup agree"
  When cron runs "tickle"
  Then we do not notice to member ".ZZA"
  And we do not notice to member ".ZZB"
  And we do not notice to member ".ZZD"

# Rule: whoever invited someone who stopped is told once, after nine days.

Scenario: An invited newbie stopped nine days ago
  Given these "r_invites":
  | email | inviter | code   | invited    | invitee |*
  | d@    | .ZZE    | codeD1 | %today-11d | .ZZD    |
  And member ".ZZD" has done step "signup agree"
  When cron runs "tickle"
  Then we notice "invitee slow" to member ".ZZE" with subs:
  | fullName | elapsed | step                 |*
  | Dee Four |       9 | Verify your identity |
  And we do not notice to member ".ZZD"

Scenario: An invited newbie stopped more than nine days ago
  Given these "r_invites":
  | email | inviter | code   | invited    | invitee |*
  | d@    | .ZZE    | codeD1 | %today-24d | .ZZD    |
  And members have:
  | uid  | access     |*
  | .ZZD | %today-22d |
  And member ".ZZD" has done step "signup agree"
  When cron runs "tickle"
  Then we do not notice to member ".ZZE"

# Rule: staff are reminded of a member who is ready to be activated until they are.

Scenario: A member waits to be activated
  Given members have:
  | uid  | flags  | access     |*
  | .ZZD | member | %today-22d |
  When cron runs "tickle"
  Then we tell admin "activate account" with subs:
  | uid  |*
  | .ZZD |
  And we do not notice to member ".ZZD"

# Rule: a nonmember who was invited is reminded, and so is the inviter.

Scenario: A nonmember has not accepted the invitation
  Given these "r_invites":
  | email           | inviter | code   | invited    |*
  | zot@example.com | .ZZF    | codeF1 | %today-21d |
  When cron runs "tickle"
  Then we email "nonmember" to member "zot@example.com" with subs:
  | fullName | code   | phone        | signed  | nudge         | noFrame |*
  | Flo Six  | codeF1 | 413-253-0006 | %mdY-6d | reminder last | 1       |
  And we notice "invite languishing" to member ".ZZF" with subs:
  | email           | elapsed |*
  | zot@example.com |      21 |

Scenario: A nonmember has not accepted the invitation from a not-yet-active member
  Given these "r_invites":
  | email           | inviter | code   | invited   |*
  | zot@example.com | .ZZA    | codeA1 | %today-8d |
  And members have:
  | uid  | access |*
  | .ZZA | %today |
  When cron runs "tickle"
  Then we do not email "zot@example.com"
#  Then we email "nonmember" to member "zot@example.com" with subs:
#  | inviterName | code   | site                      | nudge        | noFrame |*
#  | Abe One     | codeA1 | http://localhost/rMembers | reminder one | 1       |
  And we do not notice to member ".ZZA"

Scenario: A nonmember has accepted the invitation
  Given these "r_invites":
  | email           | inviter | code   | invited   | invitee |*
  | zot@example.com | .ZZA    | codeA1 | %today-8d | .ZZB    |
  When cron runs "tickle"
  Then we do not email "nonmember" to member "b@example.com"
  
Scenario: A nonmember has accepted an invitation from someone else instead
  Given these "r_invites":
  | email         | inviter | code   | invited   | invitee |*
  | b@example.com | .ZZA    | codeA1 | %today-8d | 0       |
  | b@example.com | .ZZD    | codeA1 | %today-5d | .ZZB    |
  When cron runs "tickle"
  Then we do not email "nonmember" to member "b@example.com"

Scenario: member has negative balance for several months
  Given members have:
  | uid  | balance | flags             | floor | wentNeg  | activated |*
  | .ZZA | -57.01  | ok,confirmed,debt | -500  | %now-16m | %now-60d  |
  When cron runs "tickle"
  Then members have:
  | uid  | floor                                                 |*
  | .ZZA | %(-500 * (1 - (1 / (%FLOOR_DECAY_MOS - (16-1))))) |
  # for example, if FLOOR_DECAY_MOS is 20, -500 would be multiplied by (1 - 1/5), resulting in a new floor of -400.
  
Skip this test doesn't work but the functionality gets tested elsewhere
Scenario: A member gets a credit line
# This fails if run on a day of the month that the previous month doesn't have (for example on 10/31)
  Given these "txs":
  | created   | amount | payer | payee | purpose |*
  | %today-1m |    300 | .ZZE | .ZZF | gift    |
  When cron runs "tickle"
  Then members have:
  | uid  | floor |*
  | .ZZE |   -50 |
Resume
#  And we notice "new floor|no floor effect" to member ".ZZE" with subs:
#  | limit |*
#  |  $50 |
# (feature temporarily disabled)

# only works if not the first of the month
#Scenario: A member gets no new credit line because it's the wrong day
#  Given these "txs2":
#  | payee | amount | created   |*
#  | .ZZE  | 500   | %today-6w |
#  And these "txs":
#  | created   | amount | payer | payee | purpose |*
#  | %today-5w |    300 | .ZZE | .ZZF | gift    |
#  When cron runs "tickle"
#  Then members have:
#  | uid  | floor |*
#  | .ZZE |     0 |

Skip (such a change doesn't get reported, but it still happens)
Scenario: A member gets no new credit line because the change would be minimal
  Given balances:
  | uid  | rewards |*
  | .ZZE | 500 |
  And members have:
  | uid  | floor |*
  | .ZZE |    49 |  
  And these "txs":
  | created   | amount | payer | payee | purpose |*
  | %today-5w |    300 | .ZZE | .ZZF | gift    |
  When cron runs "tickle"
  Then members have:
  | uid  | floor |*
  | .ZZE |    49 |
