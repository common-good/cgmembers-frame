Feature: CGPay step done
AS the node cgpay app
I WANT PHP to finish the setup task when I have saved the last step left
SO the account is activated with PHP's own rules, email and first bank transfer, and the member sees PHP's message.

Setup:
  Given members:
  | uid  | fullName | email | phone        | flags    | helper | federalId | floor |*
  | .ZPA | Abe One  | a@    | +14135550101 | ok,admin | 0      |           | 0     |
  | .ZPD | Dee Four | d@    | +14135550104 | ided     | .ZPA   | 123456789 | 0     |

# Rule: After the last step, the task ends and a verified member's account is activated

Scenario: The node app saved a new member's last step
  Given member ".ZPD" has "person" steps done: "signup agree verifyid photo contact preferences donate verifyemail"
  And members have:
  | uid  | steps |*
  | .ZPD | 5367  |
  # 5367 is those steps plus fund (bit 4), with the task still set: as node's stepDone leaves it
  When cgpay posts "step-done" with:
  | uid  | step |*
  | .ZPD | fund |
  Then we reply "ok" with JSON values:
  | url | message |*1
  |     | Your information has been saved. Your signup is complete, and your account is ready to use. You can now pay and receive payments. Thank you for joining us! |
  And members have:
  | uid  | flags            | task |*
  | .ZPD | ok,ided,member   |      |
  And member ".ZPD" steps left ""

Scenario: The node app saved the last step of a new member whom staff must approve
  Given members have:
  | uid  | federalId |*
  | .ZPD |           |
  And member ".ZPD" has "person" steps done: "signup agree verifyid photo contact preferences donate verifyemail"
  And members have:
  | uid  | steps |*
  | .ZPD | 5367  |
  When cgpay posts "step-done" with:
  | uid  | step |*
  | .ZPD | fund |
  Then we reply "ok" with JSON values:
  | url | message |*1
  |     | Your information has been saved. Your signup is complete. Your account will be ready to use as soon as a staff member approves it. You will get an email then. |
  And members have:
  | uid  | flags       | task |*
  | .ZPD | ided,member |      |

# Rule: The end of signup is said once; a setting changed later is only saved

Scenario: The node app saved a step again after signup
  Given member ".ZPD" has "person" steps done: "all"
  When cgpay posts "step-done" with:
  | uid  | step |*
  | .ZPD | fund |
  Then we reply "ok" with JSON values:
  | url | message                         |*1
  |     | Your information has been saved. |

Scenario: The node app saved the last step of a new member with a bank account and refills
  Given members have:
  | uid  | bankAccount      | refill | minimum | achMin |*
  | .ZPD | USkk211870281123 | 1      | 300     | 20     |
  And member ".ZPD" has "person" steps done: "signup agree verifyid photo contact preferences donate verifyemail"
  And members have:
  | uid  | steps |*
  | .ZPD | 5367  |
  When cgpay posts "step-done" with:
  | uid  | step |*
  | .ZPD | fund |
  Then we reply "ok" with JSON values:
  | url | message |*1
  |     | ?       |
  And members have:
  | uid  | floor |*
  | .ZPD | -200  |
  And these "txs2":
  | payee | amount |*
  | .ZPD  | 200    |
  And we message "approved" to member ".ZPD" with subs:
  | youName  | inviterName | otherName |*
  | Dee Four | Abe One     |           |

# Rule: With steps still left, it says where to go next

Scenario: The node app saved a step with a PHP step still left
  Given member ".ZPD" has "person" steps done: "signup agree verifyid photo contact preferences donate fund"
  When cgpay posts "step-done" with:
  | uid  | step |*
  | .ZPD | fund |
  Then we reply "ok" with JSON values:
  | url                  | message                                          |*1
  | settings/verifyemail | Your information has been saved. Step completed! |
  And members have:
  | uid  | flags | task   |*
  | .ZPD | ided  | person |

# Rule: Only a step already done counts, so the endpoint cannot be used to skip one

Scenario: The node app names a step that is not done
  Given member ".ZPD" has "person" steps done: "signup agree verifyid photo contact preferences donate verifyemail"
  When cgpay posts "step-done" with:
  | uid  | step |*
  | .ZPD | fund |
  Then we reply "ok" with JSON values:
  | url           | message |*1
  | settings/fund |         |
  And members have:
  | uid  | flags | task   |*
  | .ZPD | ided  | person |

Scenario: The node app names no real step
  When cgpay posts "step-done" with:
  | uid  | step |*
  | .ZPD | zot  |
  Then we reply "syntax" with: "?"
