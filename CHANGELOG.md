# Changelog

## Unreleased

- Add `ExBuro.Errors` and `ExBuro.Errors.Error`.
- Add `ExBuro.Crud`, `ExBuro.Api` and `ExBuro.Ecto`.
- Add `ExBuro.Events`, `ExBuro.Events.Event`, `ExBuro.Events.Topics` and `ExBuro.Events.PubSub`.
- Add `ExBuro.Resource` and the `ExBuro.Resource.Auth` behaviour.
- `ExBuro.Resource` validates before it checks `auth:`: the auth module gets the query struct of a read and the entity of a write, and the changeset checked is the one written.
