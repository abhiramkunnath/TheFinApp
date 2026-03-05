- [x] Verify that the copilot-instructions.md file in the .github directory is created.

- [x] Clarify Project Requirements
  - Ask for project type, language, and frameworks if not specified. Skip if already provided.

- [x] Scaffold the Project
  - Ensure that the previous step has been marked as completed.
  - Call project setup tool with projectType parameter.
  - Run scaffolding command to create project files and folders using '.' as the working directory.
  - If no appropriate projectType is available, search documentation using available tools, or create the structure manually using file tools.

- [x] Customize the Project
  - Verify that all previous steps have been completed successfully and marked as completed.
  - Develop a plan to modify the codebase according to user requirements and apply changes with the right tools. Skip for simple hello-world work.

- [x] Install Required Extensions
  - Only install extensions provided by the get_project_setup_info tool. None needed so far.

- [x] Compile the Project
  - Verify previous steps, install missing dependencies, run diagnostics, and resolve issues. `flutter analyze` should run clean.

- [x] Create and Run Task
  - If the project needs a task, use create_and_run_task. Existing flutter-run task covers current needs; no new task created.

- [ ] Launch the Project
  - Prompt the user for debug mode before launching.

- [x] Ensure Documentation is Complete
  - Keep README.md and this file current with project information. Remove HTML comments.

Execution Guidelines
- Track progress through this checklist and mark each step after completion.
- Avoid verbose explanations or large command outputs; note if a step is skipped.
- Use the current directory as the project root and avoid creating extra folders unless requested.
- Only include media or links when explicitly required.
- Ask for clarification when features are uncertain.
