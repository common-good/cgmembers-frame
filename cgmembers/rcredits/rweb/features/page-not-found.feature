Feature: Page Not Found
AS a member
I WANT a clear answer when my browser asks for a page or file that does not exist
SO I know what happened, and staff hear about missing pictures.

Setup:
  Given members:
  | uid  | fullName | flags  |*
  | .ZZA | Abe One  | ok     |

# Rule: A missing picture tells staff, since it is usually a member's photo
Scenario: A member's browser asks for a missing picture
  When member ".ZZA" visits page "nothing-here.jpg"
  Then we tell admin "page not found" with subs: ""

# Rule: An iPhone's request for the home screen icon gets the icon, not a staff alert
Scenario: A member's iPhone asks for the home screen icon
  When member ".ZZA" visits page "apple-touch-icon.png"
  Then we exit showing just "apple-touch-icon.png"
  And we do not tell admin "page not found"

Scenario: A member's iPhone asks for the precomposed home screen icon
  When member ".ZZA" visits page "apple-touch-icon-precomposed.png"
  Then we exit showing just "apple-touch-icon.png"
  And we do not tell admin "page not found"
