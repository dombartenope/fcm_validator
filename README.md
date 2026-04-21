# FCM Project Information Retrieval Script

This script retrieves project information from Google Firebase using a service account JSON file. It validates the JSON file, fetches an access token, and retrieves the project details.

## Prerequisites

- Ruby (version 2.5 or higher)

## Installation
1. **Install Ruby**: Ensure Ruby is installed on your system. You can download it from [ruby-lang.org](https://www.ruby-lang.org/en/downloads/).
2. Run `./setup`

## Usage
Put the service account JSON file in this directory and run (replace the name of the file):
```sh
./get_project_info.rb ./service_account.json
```
To run against the service account permissions, and determine if the correct permissions are granted:
```sh
./validate_fcm_credentials.rb ./service_account.json
```

The script:
1. Validates the JSON: parses, & checks for required keys.
2. Fetches the Access Token: uses the service account JSON to fetch an access token from Google
3. Retrieves the Project Info: retrieves and displays the project info from Firebase.

## Error Handling
The script provides specific error messages for the following situations:
* Invalid JSON format.
* Missing required keys in the JSON file.
* Failure to fetch the access token.
* Failure to retrieve project information.

