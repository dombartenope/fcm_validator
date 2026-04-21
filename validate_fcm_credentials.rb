#!/usr/bin/env ruby
# frozen_string_literal: true

require 'json'
require 'googleauth'
require 'stringio'
require 'net/http'
require 'uri'

REQUIRED_KEYS = ['type', 'project_id', 'private_key', 'client_email', 'client_id',
                 'auth_uri', 'token_uri', 'auth_provider_x509_cert_url',
                 'client_x509_cert_url'].freeze

def check_firebase_management_api(access_token, project_id)
  # Try to access Firebase Management API (firebase.projects.get permission)
  uri = URI("https://firebase.googleapis.com/v1beta1/projects/#{project_id}")
  http = Net::HTTP.new(uri.host, uri.port)
  http.use_ssl = true

  request = Net::HTTP::Get.new(uri)
  request['Authorization'] = "Bearer #{access_token}"

  response = http.request(request)

  return response.code == '200'
rescue => e
  return false
end

def check_fcm_api(access_token, project_id)
  # Test FCM API access (cloudmessaging.messages.create permission)
  uri = URI("https://fcm.googleapis.com/v1/projects/#{project_id}/messages:send")
  http = Net::HTTP.new(uri.host, uri.port)
  http.use_ssl = true

  request = Net::HTTP::Post.new(uri)
  request['Authorization'] = "Bearer #{access_token}"
  request['Content-Type'] = 'application/json'

  # Minimal valid FCM message with validate_only flag
  test_message = {
    validate_only: true,
    message: {
      token: "dummy_token_for_validation",
      notification: {
        title: "Test",
        body: "Test"
      }
    }
  }

  request.body = test_message.to_json
  response = http.request(request)

  # 400 with INVALID_ARGUMENT means we have FCM access but invalid token (expected)
  # 403 means no FCM permissions
  return response.code == '400' && response.body.include?('INVALID_ARGUMENT')
rescue => e
  return false
end

def validate_fcm_credentials(service_account_json)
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

  # Request both FCM and Firebase Management scopes
  scope = [
    'https://www.googleapis.com/auth/firebase.messaging',
    'https://www.googleapis.com/auth/firebase'
  ]

  json_key_io = StringIO.new(service_account_json)

  authorizer = Google::Auth::ServiceAccountCredentials.make_creds(
    json_key_io: json_key_io,
    scope: scope
  )

  begin
    token_response = authorizer.fetch_access_token!
    access_token = token_response['access_token']

    puts "\n" + "="*70
    puts "SERVICE ACCOUNT VALIDATION REPORT"
    puts "="*70
    puts "\n📋 Service Account Details:"
    puts "   Project ID: #{account_obj['project_id']}"
    puts "   Service Account: #{account_obj['client_email']}"
    puts "   Authentication: ✅ Successful"

    puts "\n🔍 Checking Permissions Required by OneSignal:"
    puts "-"*70

    # Check FCM permissions
    has_fcm = check_fcm_api(access_token, account_obj['project_id'])

    # Check Firebase Management permissions
    has_firebase_management = check_firebase_management_api(access_token, account_obj['project_id'])

    puts "\n1. Firebase Cloud Messaging (FCM) Permissions:"
    puts "   Required: cloudmessaging.messages.create"
    puts "   Role needed: roles/firebasemessaging.admin"
    if has_fcm
      puts "   Status: ✅ FOUND - Can send FCM messages"
    else
      puts "   Status: ❌ MISSING - Cannot send FCM messages"
    end

    puts "\n2. Firebase Management API Permissions:"
    puts "   Required: firebase.projects.get"
    puts "   Role needed: roles/firebase.viewer"
    if has_firebase_management
      puts "   Status: ✅ FOUND - Can access project metadata"
    else
      puts "   Status: ❌ MISSING - Cannot access project metadata"
    end

    puts "\n" + "="*70
    puts "ONESIGNAL COMPATIBILITY CHECK"
    puts "="*70

    if has_fcm && has_firebase_management
      puts "\n✅ ALL PERMISSIONS FOUND!"
      puts "This service account WILL work with OneSignal."
      puts "You can upload this JSON file to the OneSignal dashboard."
    elsif has_fcm && !has_firebase_management
      puts "\n⚠️  PARTIAL PERMISSIONS DETECTED!"
      puts "\nThis service account has FCM permissions but is MISSING Firebase Management permissions."
      puts "OneSignal will REJECT this credential file."
      puts "\n🔧 TO FIX:"
      puts "1. Go to: https://console.cloud.google.com/iam-admin/iam"
      puts "2. Select project: #{account_obj['project_id']}"
      puts "3. Find: #{account_obj['client_email']}"
      puts "4. Click edit (pencil icon)"
      puts "5. Add role: 'Firebase Viewer' (roles/firebase.viewer)"
      puts "6. Save and wait 1-2 minutes"
      puts "7. Try uploading to OneSignal again"
    elsif !has_fcm && has_firebase_management
      puts "\n⚠️  INCORRECT PERMISSIONS!"
      puts "This service account has Firebase Management but NOT FCM permissions."
      puts "It needs FCM permissions to send notifications."
      puts "\nAdd role: 'Firebase Cloud Messaging Admin'"
    else
      puts "\n❌ NO REQUIRED PERMISSIONS FOUND!"
      puts "This service account needs both:"
      puts "  - Firebase Cloud Messaging Admin"
      puts "  - Firebase Viewer"
    end

    puts "\n" + "="*70 + "\n"

    return has_fcm && has_firebase_management
  rescue => e
    raise "Failed to validate permissions: #{e.message}"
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
  success = validate_fcm_credentials(service_account_json)
  exit success ? 0 : 1
rescue ArgumentError => e
  puts "Validation error: #{e.message}"
  exit 1
rescue => e
  puts "An error occurred: #{e.message}"
  exit 1
end