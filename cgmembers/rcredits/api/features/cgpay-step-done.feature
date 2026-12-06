Feature: CGPay step done
AS the node cgpay app
I WANT PHP to finish the setup task when I have saved the last step left
SO the account is activated with PHP's own rules, email and first bank transfer, and the member sees PHP's message.

Setup:
  Given members:
  | uid  | fullName | email | phone        | flags    | helper | federalId | floor |*
  | .ZPA | Abe One  | a@    | +14135550101 | ok,admin |        |           | 0     |
  | .ZPD | Dee Four | d@    | +14135550104 | ided     | .ZPA   | 123456789 | 0     |

# Rule: After the last step, the task ends and a verified member's account is activated

Scenario: The node app saved a new member's last step
  Given member ".ZPD" has "person" steps done: "signup agree verifyid photo contact preferences donate verifyemail fund"
  When cgpay posts "step-done" with:
  | uid  | step |*
  | .ZPD | fund |
  Then we reply "ok" with JSON values:
  | url | message |*1
  |     | ?       |
  And members have:
  | uid  | flags            | task |*
  | .ZPD | ok,ided,member   |      |
  And member ".ZPD" steps left ""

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
