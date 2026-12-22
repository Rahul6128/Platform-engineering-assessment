# Platform Engineering Assessment

- [Task 1: Placement portal on AWS](task-1/)
- [Task 2: Delayed delivery queue](task-2/)

Design work only. Nothing here has been deployed to AWS.

## AI use
I used an AI assistant to help draft these files. The SQL was executed on a local PostgreSQL during drafting; the pipeline got syntax checks only.
What I verified myself: the diagrams render and match the written design, the queue capacity and drain calculations, and how the unique constraint makes retries safe. The figure of 40 requests/s per task is an untested assumption.
