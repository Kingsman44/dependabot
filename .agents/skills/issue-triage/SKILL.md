---
name: issue-triage
description: Analyze and triage GitLab issues.
compatibility: Requires glab CLI authenticated against the repository's GitLab instance.
metadata:
  slash-command: /triage
---

## Overview

Triage a GitLab issue by fetching its full description and all discussion comments, performing a structured analysis, and optionally posting the analysis back as a comment.

## Steps

### 1. Ask for issue ID

Ask the user for the issue ID or URL to triage:

> "Which issue would you like to triage? Please provide the issue ID (e.g. `123`) or full URL."

### 2. Fetch issue details and discussions

Run both commands to gather the full context:

```bash
# Fetch issue title, description, labels, assignees, milestone
glab issue view <issue-id> --output json

# Fetch all comments and discussion activity
glab issue view <issue-id> --comments
```

If the user supplied a URL instead of a numeric ID, pass the URL directly to `glab issue view`.

### 3. Analyze the issue

Review the fetched content and produce a structured analysis covering:

**Problem breakdown**

- Summarize the reported problem in one or two sentences.
- Identify the affected component(s) or area(s) of the codebase.
- Note any error messages, stack traces, or reproduction steps mentioned.
- Highlight any related issues, MRs, or external links referenced in the discussion.

**Root cause hypotheses**

- List likely root causes based on the available information, ranked by probability.
- Call out any information that is missing and would help confirm the root cause.

**Proposed solution steps**

- Provide a concrete, ordered list of investigation or implementation steps.
- Reference specific files, modules, or subsystems where work is likely needed, based on the repository structure.
- Suggest acceptance criteria or test cases that would confirm the fix.

**Open questions**

- List questions for the reporter or team that would clarify scope or unblock progress.

### 4. Present the analysis

Display the full analysis to the user in clear Markdown.

### 5. Offer to post as a comment

After presenting the analysis, ask:

> "Would you like me to post this analysis as a comment on issue #<issue-id>?"

If the user confirms, post the comment using:

```bash
glab issue note <issue-id> --message "<analysis markdown>"
```

The comment must always include a footer identifying the AI model that performed the triage. Use the model name you know yourself to be at the time of posting. The comment must also ping the issue author so they are notified of the analysis — extract the author's username from the `glab issue view --output json` output (field: `author.username`) and include `@<username>` at the top of the comment body.

Format the full comment as follows:

```markdown
@<author-username> — triage analysis below.

<details>
<summary>Issue Triage Analysis</summary>

<analysis here>

</details>

---

_Triage performed by [model name]_
```

If the analysis is short enough not to need a collapsible section, still include the ping and footer:

```markdown
@<author-username> — triage analysis below.

<analysis here>

---

_Triage performed by [model name]_
```

## Notes

- Always run `glab issue view --comments` to capture discussion context—important context is often in replies, not the original description.
- If `glab` is not authenticated, prompt the user to run `glab auth login` first.
- Do not post the comment unless the user explicitly confirms.
- Keep the analysis factual and based on the fetched content. Clearly mark any assumptions.
