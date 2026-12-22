# First build, 22 December 2026

I started with the smallest workflow I could test end to end. I submitted an incident through the frontend proxy, checked that the API listed it as open, then resolved it. I also sent a blank title to make sure the API rejected it. These tests ran against the actual containers in [the first CI run](https://github.com/saipavan100/aks-intelligent-operations/actions/runs/51115850035).

The application passed. Infrastructure validation failed before I had created a single Azure resource. Enabling Azure RBAC on AKS also required a tenant or an administrator group in the provider configuration. I used the tenant from the active Azure identity. That keeps a subscription-specific value out of the module and gives me one less setting to maintain.

For the blog, capture the failed validation alongside the corrected run. The useful detail is the provider error, so crop the screenshot to the validation step.
