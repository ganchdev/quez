# Quez

A quiz app

## Pre-requisites
- Ruby 3.3.5
- bundler
- imagemagick or libvips

## Configuration

Configuration ENV variables are managed via [dotenv](https://github.com/motdotla/dotenv) and examples could be seen in the `.env.local.example` file.

## Running

The recommended way for running this application in development is to use Foreman. This is useful for running all the components required.

First, make sure everything is setup:

```
./bin/setup
```

To run everything in for development purposes, just run:

```
./bin/dev
```

For production use, this application will be run within a container and Foreman will not be used.

## Tests and linting

To run tests for this application, you can simply execute as needed.

```
./bin/rails test
```

Run Rubocop via:

```
./bin/rubocop
```

## Troubleshooting

**Port 5000 in use**  
macOS uses port 5000 for AirPlay Receiver. The default is now 3000. If you have an existing `.env.local` with `PORT=5000`, change it to `PORT=3000` and `APP_HOST=http://localhost:3000`.  
[More info](https://nono.ma/port-5000-used-by-control-center-in-macos-controlce)

**bundle install times out (but curl works)**  
On macOS, Ruby's Net::HTTP can hang when IPv6 is enabled.

CLI fix (recommended):
```bash
make fix-ipv6
```
Or for Ethernet: `make fix-ipv6 SERVICE="Ethernet"`

GUI fix: System Preferences → Network → Advanced → TCP/IP → Configure IPv6: **Link-local only**  
[More info](https://rob.co.bb/posts/2018-10-22-yak-shave-gem-install-issue/)
