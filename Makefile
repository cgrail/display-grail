.PHONY: test dmg release

# The ad-hoc signature lets the tests run on a Mac without a certificate, like in GitHub Actions.
test: ## Run the tests
	xcodebuild test -quiet -project DisplayGrail.xcodeproj -scheme DisplayGrail \
	  -destination 'platform=macOS' -derivedDataPath DerivedData \
	  CODE_SIGN_STYLE=Manual CODE_SIGN_IDENTITY=- DEVELOPMENT_TEAM=

dmg: ## Build the dmg
	scripts/make-dmg.sh build

release: ## Publish a new version on GitHub
	scripts/make-dmg.sh
