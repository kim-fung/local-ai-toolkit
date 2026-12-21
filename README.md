# windows-local-ai

**Status: design and research.** No installable skills or verified integrations yet. This is an independent project.

> Add on-device image understanding to my Electron application, using hardware acceleration wherever available.

The goal is for a coding agent to turn that request into a working feature. If the app needs alt text, the agent should test whether the result describes the scene. A classifier returning “dog” would miss the difference between a dog sleeping on a sofa and one catching a frisbee.

The agent should inspect the project, explain its choice, implement the feature and show what actually ran. If it cannot confirm which processor handled the image, the report should say so.

## First release

| Developer request | Evidence required |
|---|---|
| Copy text from receipts in an existing .NET app | Correct fields on unseen receipts, usable behavior on blank images and unsupported devices |
| Summarize notes locally in a new app | Faithful summaries after disconnecting, cancellation and recovery from a missing model |
| Describe photos in an existing Electron app | Meaningful descriptions, packaged inference, acceleration evidence where available and preservation of other platforms |
