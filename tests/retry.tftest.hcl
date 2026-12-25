# The provider looks for a retry expression in every answer from Graph, one that worked included. One that
# fits an answer that worked would send the call again, so the module ties each to an answer that failed.

mock_provider "msgraph" {}

run "a_retry_expression_only_fits_an_answer_that_failed" {
  command = plan

  variables {
    retry_error_message_regex = ["displayName", "(?i)DOES NOT EXIST", "RESPONSE 403"]
  }

  assert {
    condition = length(local.retry.error_message_regex) == 3 && alltrue([
      for expression in local.retry.error_message_regex :
      length(regexall(expression, "POST https://graph.microsoft.com/beta/things\nRESPONSE 201: 201 Created\nERROR CODE UNAVAILABLE\n{ \"displayName\": \"does not exist\" }")) == 0
    ])
    error_message = "No expression may fit an answer that worked, whatever words it holds."
  }

  assert {
    condition = alltrue([
      for i, answer in [
        "RESPONSE 400: 400 Bad Request\nERROR CODE: BadRequest\n{ \"message\": \"displayName is taken\" }",
        "RESPONSE 400: 400 Bad Request\nERROR CODE: BadRequest\n{ \"message\": \"It does not exist\" }",
        "RESPONSE 403: 403 Forbidden\nERROR CODE: Forbidden",
      ] : length(regexall(local.retry.error_message_regex[i], "POST https://graph.microsoft.com/beta/things\n${answer}")) == 1
    ])
    error_message = "Each expression should fit the error it was written for."
  }
}

run "null_means_no_expressions" {
  command = plan

  assert {
    condition     = local.retry == null
    error_message = "Without any, the retries are left to the provider."
  }
}

# The provider refuses an empty list, in an error that does not name the input.
run "an_empty_list_means_no_expressions" {
  command = plan

  variables {
    retry_error_message_regex = []
  }

  assert {
    condition     = local.retry == null
    error_message = "An empty list should count as one that was not given."
  }
}
