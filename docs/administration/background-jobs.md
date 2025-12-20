# Background jobs

Application uses [Good Job](https://github.com/bensheldon/good_job) to run scheduled dependency update jobs and other service jobs. Good Job provides a Web UI to view and manage jobs. It is served at `/jobs` path of application, like `http://localhost:3000/jobs`. This page can be useful to debug issues with jobs.
