# Reports machine credentials — coordinated candidate

The three independent capabilities are:

| Capability | Source environment variable |
| --- | --- |
| dhole.reports.internal.templates.generate | DHOLE_REPORTS_TEMPLATE_KEY |
| dhole.reports.internal.quote-groups.generate | DHOLE_REPORTS_QUOTE_GROUP_KEY |
| dhole.reports.internal.tabular.generate | DHOLE_REPORTS_TABULAR_KEY |

Provision three distinct cryptographically random values (at least 32 bytes of entropy each) in the protected host environment sources for each environment. Staging and production must not share values. Do not commit or print credentials. The deployment overlay maps the same operation-specific value to its Pricing client and Reports endpoint. A missing or reused credential fails closed. The previous shared key is not accepted by the new code.

Before any merge, verify the host compose include, provision values, and verify that no other consumers use the retired shared contract. Validate all three successful requests and all six incorrect-operation credential combinations, absent/duplicate headers and JWT mixing. Deploy coordinated versions only after CI and review; validate report generation, authorization, and realtime regression in staging before promoting the same release to master. The original 911-row proposal has not been recovered, so the cumulative 900 count is provisional arithmetic, not certified coverage.

Protected credential provisioning and runtime validation have not been performed by this commit.
