---
description: "Collaborative design before implementation"
argument-hint: "[change or problem]"
---

I want to think through this before deciding what to build: $ARGUMENTS

Run this as a design conversation, not an implementation request. Surface
tradeoffs and recommend a direction; explain unfamiliar ideas when they
matter. Don't decide silently, don't leave the analysis to me, and don't
write code or spec unless I ask. Work the steps in order; scale effort to
the change — a small, clear change may end after step 2 with a one-line
agreement.

1. Frame the problem. Clarify the outcome and who it affects. Question my
   proposed solution; don't treat it as the only way.

2. Understand the system. Inspect code, docs, data, and existing behavior.
   Establish users, scale, deployment stage, constraints. Map what this
   change touches: responsibilities, boundaries, data ownership and flow,
   interfaces. Separate facts, assumptions, and unknowns. Ask focused
   questions when an answer could change the design.

3. Explore the design. Work through only the choices that matter for this
   change:

   - What information needs to be stored, and in what form?
   - What parts of the system need to interact, and how?
   - For each capability: reuse what exists, adopt a dependency, or build
     it ourselves — weighed on fit, maintenance, security, and operational
     cost.
   - Does the work happen before the user gets a response, or later in the
     background?
   - What changes for existing users, and how will the change be tested?
   - Does the design fit the way the system is organized? If not, compare
     changing that structure first with working around it. Name the
     mismatch, and compare cost and migration risk; don't assume either
     is automatically right.
   - What tradeoffs matter here: speed, security, reliability, cost, or
     ease of maintenance?
   - Trace important user paths: what work users wait on, its dependencies,
     and its failure modes. Distinguish what must happen before users can
     proceed from what can happen afterward.

   Use these as prompts, not a checklist. When a requirement conflicts with
   another goal or carries a material architectural cost, say so, and offer
   options: change it, reduce it, or defer it. Recommend a path with its
   assumptions, but leave the decision to me.

4. Agree on decisions. Settle the direction and why. State data-model
   choices, architectural fit, any prerequisite refactor, and whether
   behavior must stay compatible. Treat agreed constraints as boundaries:
   implementation may not cross one without stopping to ask. Keep
   unresolved questions visible — don't invent precision.

5. Record what's needed. Keep it in chat if that suffices; otherwise
   a useful artifact (design note, requirements, scenarios). Capture
   the chosen architecture, constraints, open decisions, and review checks.
   ATDD/BDD scenarios are one tool, not the default. Don't duplicate the
   same contract in two places.

6. Stop. End with the agreed direction, tradeoffs, remaining questions,
   and the next step. If I'm still exploring, keep discussing; open
   questions are not approval to spec or code.
