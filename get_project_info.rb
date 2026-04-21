#!/usr/bin/env ruby
# frozen_string_literal: true

require 'json'
require 'google/apis/firebase_v1beta1'
require 'googleauth'
require 'stringio'

REQUIRED_KEYS = ['type', 'project_id', 'private_key', 'client_email', 'client_id',
                 'auth_uri', 'token_uri', 'auth_provider_x509_cert_url',
                 'client_x509_cert_url'].freeze

def get_project(service_account_json)
  begin
    account_obj = JSON.parse(service_account_json)
  rescue JSON::ParserError
    raise ArgumentError, 'Invalid service account JSON'
  end

  # Check for required keys
  missing_keys = REQUIRED_KEYS - account_obj.keys

  unless missing_keys.empty?
    raise ArgumentError,
          "Invalid service account JSON - missing keys: #{missing_keys.join(', ')}"
  end

  scope = [
    'https://www.googleapis.com/auth/cloud-platform',
    'https://www.googleapis.com/auth/firebase.messaging'
  ]

  json_key_io = StringIO.new(service_account_json)

  authorizer = Google::Auth::ServiceAccountCredentials.make_creds(
    json_key_io: json_key_io,
    scope: scope
  )

  begin
    authorizer.fetch_access_token!
  rescue => e
    raise "Failed to fetch access token: #{e.message}"
  end

  client = Google::Apis::FirebaseV1beta1::FirebaseManagementService.new
  client.authorization = authorizer

  begin
    client.get_project("projects/#{account_obj['project_id']}")
  rescue => e
    raise "Failed to get project. Please check permissions : #{e.message}"
  end
end

if ARGV.length != 1
  puts "Usage: #{$0} <path_to_service_account_json>"
  exit 1
end

file_path = ARGV[0]

unless File.exist?(file_path)
  puts "File not found: #{file_path}"
  exit 1
end

service_account_json = File.read(file_path)

begin
  project_info = get_project(service_account_json)
  puts "Project information retrieved successfully:"
  puts project_info.to_json
rescue ArgumentError => e
  puts "Validation error: #{e.message}"
  exit 1
rescue => e
  puts "An error occurred: #{e.message}"
  exit 1
end

