Feature: Locks
AS a Developer
I WANT a request to step aside quietly when another request holds the lock it wants
SO two requests at once neither crash nor send a staff alert.

# Rule: a lock has one holder at a time; a request that loses the race for it is told no, with no error and no alert

Scenario: A request takes a free lock
  Given no request holds lock "zzLock"
  When this request asks for lock "zzLock"
  Then this request gets lock "zzLock": "yes"

Scenario: A request asks for a lock another request holds
  Given another request holds lock "zzLock", expired: "no"
  When this request asks for lock "zzLock"
  Then this request gets lock "zzLock": "no"

Scenario: A request takes a lock whose holder let it expire
  Given another request holds lock "zzLock", expired: "yes"
  When this request asks for lock "zzLock"
  Then this request gets lock "zzLock": "yes"
