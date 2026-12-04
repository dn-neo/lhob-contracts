# lhob-contracts

The gRPC contracts between the lhob services: the `.proto` files, and the Go
code generated from them that the services import.

| Service | Contract | Go package | Called by |
|---|---|---|---|
| inventory-service | [`proto/inventory/v1/inventory.proto`](proto/inventory/v1/inventory.proto) | `github.com/dn-neo/lhob-contracts/gen/go/inventory/v1` | api |
| payment-service | [`proto/payment/v1/payment.proto`](proto/payment/v1/payment.proto) | `github.com/dn-neo/lhob-contracts/gen/go/payment/v1` | api |

The comment on each RPC says what it does and which gRPC status codes it
returns on purpose.

## Using it in a service

```bash
go get github.com/dn-neo/lhob-contracts@v0.1.0
```

The repo is public, so this needs no credentials: Go downloads it through
proxy.golang.org like any open-source module.

Serving a contract (inventory-service):

```go
import inventoryv1 "github.com/dn-neo/lhob-contracts/gen/go/inventory/v1"

type server struct {
	inventoryv1.UnimplementedInventoryServiceServer
	repo InventoryRepository
}

func (s *server) GetProduct(ctx context.Context, req *inventoryv1.GetProductRequest) (*inventoryv1.GetProductResponse, error) {
	// ...
	return nil, status.Error(codes.NotFound, "product not found")
}

grpcServer := grpc.NewServer()
inventoryv1.RegisterInventoryServiceServer(grpcServer, &server{repo: repo})
```

Calling it (api):

```go
conn, err := grpc.NewClient("inventory-service:9091",
	grpc.WithTransportCredentials(insecure.NewCredentials()))
inventory := inventoryv1.NewInventoryServiceClient(conn)

resp, err := inventory.ReserveStock(ctx, &inventoryv1.ReserveStockRequest{
	OrderId: orderID, ProductId: 1, Quantity: 2,
})
switch status.Code(err) {
case codes.NotFound: // no such product
case codes.FailedPrecondition: // not enough stock
}
```

## Changing a contract

1. Edit the `.proto` file under `proto/`.
2. Run `make`: it lints, regenerates `gen/go`, and builds. Commit the
   `.proto` and `gen/go` changes together.
3. Open a pull request. CI checks the lint rules, that `gen/go` matches the
   protos, and that nothing breaks a service built against `main`.

Services are deployed one at a time, so for a while an old client talks to a
new server or the other way round. That works as long as changes only add
things. `buf breaking` enforces this:

- New fields get new numbers. New RPCs and new enum values are fine.
- Never change a field's number, type or name, and never reuse a number. To
  remove a field, mark its number and name `reserved`.
- Deploy the server first, then the client that uses the new field or RPC.
- If you really need an incompatible change, add a new package next to the
  old one (`inventory.v2`) and move callers over.

## Releasing

After the change is merged to `main`:

```bash
git tag v0.2.0
git push origin v0.2.0
```

Then in each service: `go get github.com/dn-neo/lhob-contracts@v0.2.0`.

- **A pushed tag is permanent.** Once anyone downloads it, proxy.golang.org
  keeps a copy and sum.golang.org records its checksum. Never move or delete
  a tag: builds fail with a checksum mismatch. To withdraw a bad release, add
  `retract v0.2.0` to `go.mod` and tag the next version.
- Right after tagging, ask for the exact version. `@latest` can take up to
  about 30 minutes to see a new tag.
- Stay on v0.x or v1.x. A v2.0.0 tag would make Go require the module path to
  end in `/v2`.

## Trying a change in a service before releasing

In the service's folder, point Go at your local copy with a workspace:

```bash
go work init . /path/to/lhob-contracts
```

Delete `go.work` (or keep it out of git) when you are done. Docker builds
can't see the local copy, so they fail if it is committed.

## Tools

`make tools` installs buf, protoc-gen-go and protoc-gen-go-grpc into `./bin`
(ignored by git) at the versions at the top of the [Makefile](Makefile), so
the only thing you need installed is Go. The other `make` targets install
them when they are missing.

| Target | What it does |
|---|---|
| `make` | lint, generate, build: run it before you commit |
| `make gen` | regenerate `gen/go` from `proto/` |
| `make lint` | buf's style rules and formatting |
| `make format` | format the protos in place |
| `make breaking` | compare with `main` and fail on breaking changes |
| `make build` | compile and vet the generated code |
