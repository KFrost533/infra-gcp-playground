output "function_name" {
  description = "Names of the deployed Cloud Storage notification functions."
  value = {
    for event, function in google_cloudfunctions2_function.storage_notification :
    event => function.name
  }
}
