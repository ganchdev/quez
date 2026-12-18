# frozen_string_literal: true

source "https://rubygems.org"
git_source(:github) { |repo| "https://github.com/#{repo}.git" }

gem "annotaterb"
gem "dotenv-rails"
gem "image_processing", "~> 2.3"
gem "importmap-rails"
gem "omniauth"
gem "omniauth-github", "~> 2.0.0"
gem "omniauth-google-oauth2"
gem "omniauth-rails_csrf_protection"
gem "propshaft"
gem "puma", ">= 5.0"
gem "rails", "~> 8.1.4"
# image_processing 2.x has no backend dependencies. Active Storage uses libvips in every
# environment and requires ruby-vips itself when it first processes an image.
gem "ruby-vips", require: false
gem "sqlite3", ">= 2.1"
gem "stimulus-rails"
gem "turbo-rails"

# Use Active Model has_secure_password [https://guides.rubyonrails.org/active_model_basics.html#securepassword]
# gem "bcrypt", "~> 3.1.7"

# Windows does not include zoneinfo files, so bundle the tzinfo-data gem
gem "tzinfo-data", platforms: [:windows, :jruby]

# Use the database-backed adapters for Rails.cache, Active Job, and Action Cable
gem "solid_cable"
gem "solid_cache"
gem "solid_queue"

# Reduces boot times through caching; required in config/boot.rb
gem "bootsnap", require: false

# Add HTTP asset caching/compression and X-Sendfile acceleration to Puma [https://github.com/basecamp/thruster/]
gem "thruster", require: false

group :development, :test do
  gem "brakeman", require: false
  gem "debug", platforms: [:mri, :windows], require: "debug/prelude"
  gem "pry-remote"
  gem "rubocop", require: false
end

group :development do
  # Deploy this application anywhere as a Docker container [https://kamal-deploy.org]
  # Development-only so its SSH stack (net-ssh, openssl, ed25519, bcrypt_pbkdf) stays out of the image.
  gem "kamal", require: false
  gem "web-console"
end

group :test do
  gem "capybara"
  gem "mocha"
  gem "selenium-webdriver"
end
