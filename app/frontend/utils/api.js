export function fetch(args) {
  return args
    .apiMethod(args.requestArgs)
    .then((data) => args.onSuccess(data))
    .catch((err) => {
      args.alert.value = {
        message: err?.body?.message || err?.message || "An error occurred!",
        type: "danger"
      };
      if (args.onError) args.onError(err);
    });
}
