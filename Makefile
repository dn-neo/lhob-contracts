# Tool versions. CI runs these same targets, so it uses the same versions.
# protoc-gen-go should match google.golang.org/protobuf in go.mod.
BUF_VERSION                := v1.76.0
PROTOC_GEN_GO_VERSION      := v1.36.12
PROTOC_GEN_GO_GRPC_VERSION := v1.6.2

# Breaking changes are checked against this. CI passes the GitHub URL.
AGAINST ?= .git\#branch=main

BIN := $(CURDIR)/bin
BUF := $(BIN)/buf
# buf looks up protoc-gen-go and protoc-gen-go-grpc on PATH.
export PATH := $(BIN):$(PATH)

TOOLS := $(BIN)/.buf-$(BUF_VERSION) \
         $(BIN)/.protoc-gen-go-$(PROTOC_GEN_GO_VERSION) \
         $(BIN)/.protoc-gen-go-grpc-$(PROTOC_GEN_GO_GRPC_VERSION)

.PHONY: all tools gen lint format breaking build check-gen clean

## all: lint, generate, build. Run this before you commit.
all: lint gen build

## tools: install buf and the protoc plugins into ./bin
tools: $(TOOLS)

# The marker files carry the version in their name, so changing a version
# above installs that tool again.
$(BIN)/.buf-$(BUF_VERSION):
	GOBIN=$(BIN) go install github.com/bufbuild/buf/cmd/buf@$(BUF_VERSION)
	@touch $@
$(BIN)/.protoc-gen-go-$(PROTOC_GEN_GO_VERSION):
	GOBIN=$(BIN) go install google.golang.org/protobuf/cmd/protoc-gen-go@$(PROTOC_GEN_GO_VERSION)
	@touch $@
$(BIN)/.protoc-gen-go-grpc-$(PROTOC_GEN_GO_GRPC_VERSION):
	GOBIN=$(BIN) go install google.golang.org/grpc/cmd/protoc-gen-go-grpc@$(PROTOC_GEN_GO_GRPC_VERSION)
	@touch $@

## gen: regenerate gen/go from proto/
gen: tools
	$(BUF) generate
	go mod tidy

## lint: check the protos follow buf's style rules and are formatted
lint: tools
	$(BUF) lint
	$(BUF) format --diff --exit-code

## format: format the protos in place
format: tools
	$(BUF) format --write

## breaking: fail if proto/ breaks clients built against AGAINST (main)
breaking: tools
	$(BUF) breaking --against '$(AGAINST)'

## build: compile and vet the generated code
build:
	go build ./...
	go vet ./...

## check-gen: fail if gen/go is not what `make gen` produces (CI)
check-gen: gen
	@if [ -n "$$(git status --porcelain -- gen go.mod go.sum)" ]; then \
		echo "gen/go is out of date: run 'make gen' and commit the result"; \
		git status --porcelain -- gen go.mod go.sum; \
		exit 1; \
	fi

## clean: remove the installed tools
clean:
	rm -rf $(BIN)
