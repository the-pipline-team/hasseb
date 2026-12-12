# GitHub manual setup

Run these commands after installing and authenticating GitHub CLI. No assignees are defined.

```bash
gh label create "person:P1-core-data" --color "D73A4A" --description "P1 Core and Data"
gh label create "person:P2-logic-networking" --color "E99695" --description "P2 Logic and Networking"
gh label create "person:P3-design-navigation" --color "FBCA04" --description "P3 Design System and Navigation"
gh label create "person:P4-home-onboarding" --color "BFD4F2" --description "P4 Home and Onboarding"
gh label create "person:P5-expenses-history" --color "C2E0C6" --description "P5 Expenses and History"
gh label create "person:P6-statistics-settings-qa" --color "7057FF" --description "P6 Statistics, Settings and QA"

gh label create "type:scaffolding" --color "EDF1F4" --description "Repository or code scaffolding"
gh label create "type:feature" --color "A2EEEF" --description "Feature implementation"
gh label create "type:bug" --color "D73A4A" --description "Defect"
gh label create "type:documentation" --color "0075CA" --description "Documentation"
gh label create "type:testing" --color "BFDADC" --description "Tests or quality assurance"

gh label create "priority:high" --color "B60205" --description "High priority"
gh label create "priority:medium" --color "FBCA04" --description "Medium priority"
gh label create "priority:low" --color "0E8A16" --description "Low priority"
```

Create exactly six scaffolding issues after the labels exist:

```bash
gh issue create --title "[P1] Core and data scaffolding" --label "person:P1-core-data,type:scaffolding,priority:high" --body "Implement P1-T1 through P1-T5 using the exact ownership in TASKS.md."
gh issue create --title "[P2] Logic and networking scaffolding" --label "person:P2-logic-networking,type:scaffolding,priority:high" --body "Implement P2-T1 through P2-T4 using the exact ownership in TASKS.md."
gh issue create --title "[P3] Design system and navigation scaffolding" --label "person:P3-design-navigation,type:scaffolding,priority:high" --body "Implement P3-T1 through P3-T4 using the exact ownership in TASKS.md."
gh issue create --title "[P4] Home and onboarding scaffolding" --label "person:P4-home-onboarding,type:scaffolding,priority:high" --body "Implement P4-T1 through P4-T3 using the exact ownership in TASKS.md."
gh issue create --title "[P5] Expenses and history scaffolding" --label "person:P5-expenses-history,type:scaffolding,priority:high" --body "Implement P5-T1 through P5-T3 using the exact ownership in TASKS.md."
gh issue create --title "[P6] Statistics, settings and QA scaffolding" --label "person:P6-statistics-settings-qa,type:scaffolding,priority:high" --body "Implement P6-T1 through P6-T3 using the exact ownership in TASKS.md."
```

To create a project when GitHub project permissions are available:

```bash
gh project create --owner the-pipline-team --title "Hasseb — 5-Day Development"
```
