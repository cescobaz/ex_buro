defmodule ExBuro.Resource do
  @moduledoc """
  One `use` gives a resource its CRUD module, its events module and the
  functions of its context.

      defmodule MyApp.Rules do
        use ExBuro.Resource,
          repo: MyApp.Repo,
          auth: MyApp.Auth,
          adapter: MyApp.Events.Adapter,
          schema: MyApp.Rules.Rule,
          name: "Rule",
          topic_keys: [:id, :bot_id],
          params: [bot_id: :required],
          scope: :bot_id,
          order_by: [asc: :inserted_at, asc: :id],
          permissions: [read: :rule_read, write: :rule_write]
      end

  It defines `MyApp.Rules.Crud` (`Durc.Ecto`), `MyApp.Rules.Crud.Query` (the
  allowed params) and `MyApp.Rules.Events` (`Durc.Events`), and in the
  context `get_many/2`, `get/2`, `count/2`, `contains/3`, `create/2`,
  `update/3`, `delete/2`, `subscribe/2`, `unsubscribe/2`, `authorize/3` and
  `change/2` (the changeset of an entity, or of a new one for `nil`, for a
  form). Every one can be overridden.

  ## Options

    * `:repo` - the Ecto repo. Required.
    * `:auth` - the module that handles the `auth:` option of the functions,
      an `ExBuro.Resource.Auth`. Required.
    * `:adapter` - the `Durc.Events.Adapter` of the events module. Required.
    * `:schema` - the Ecto schema, with a `changeset/2`. Required.
    * `:name` - the name of the resource in the topics. Required.
    * `:topic_keys` - as in `Durc.Events`. Defaults to `[:id]`.
    * `:params` - the params of a query: `name: :required`,
      `name: :optional`, or `name: :either` (at least one of the `:either`
      params must be given). The type is the one of the schema field; for a
      param that is not a field, `name: {kind, type}`. `offset` and `limit`
      are always allowed. Required.
    * `:order_by` - as in `Durc.Ecto`.
    * `:filters` - as in `Durc.Ecto`; a function name is a function of the
      context.
    * `:scope` - the param, and the field of the entity, that holds the id
      of the scope given to the auth module. Required.
    * `:permissions` - the permission the auth module checks for
      `:read`, `:create`, `:update` and `:delete`; `:write` stands for the
      last three. Without one, the auth module gets `nil`.

  ## The `auth:` option

  Every context function takes it, and raises without it. The auth module
  tells what it may be, checks it on the scope of the params (a read, a
  create) or of the entity (an update, a delete), and gives the options of
  the event of a write.

  The other options go to the CRUD module.

  ## Returned values

  The ones of `Durc.Crud`, with every error as an `ExBuro.Errors.Error`.
  """

  @options [
    :repo,
    :adapter,
    :auth,
    :schema,
    :name,
    :topic_keys,
    :params,
    :order_by,
    :filters,
    :scope,
    :permissions
  ]
  @actions [:read, :create, :update, :delete]

  defmacro __using__(opts) do
    quote do
      @resource ExBuro.Resource.__config__(__MODULE__, unquote(opts), __ENV__)
      ExBuro.Resource.__define__(@resource, __ENV__)

      @doc false
      def __resource__, do: @resource

      def get_many(params, opts), do: ExBuro.Resource.read(@resource, :get_many, [params], opts)
      def get(params, opts), do: ExBuro.Resource.read(@resource, :get, [params], opts)
      def count(params, opts), do: ExBuro.Resource.read(@resource, :count, [params], opts)

      def contains(params, entity_or_id, opts),
        do: ExBuro.Resource.read(@resource, :contains, [params, entity_or_id], opts)

      def subscribe(params, opts), do: ExBuro.Resource.subscribe(@resource, params, opts)
      def unsubscribe(params, _opts \\ []), do: @resource.events.unsubscribe(params)
      def create(attrs, opts), do: ExBuro.Resource.create(@resource, attrs, opts)

      def update(entity_or_id, attrs, opts),
        do: ExBuro.Resource.update(@resource, entity_or_id, attrs, opts)

      def delete(entity_or_id, opts), do: ExBuro.Resource.delete(@resource, entity_or_id, opts)

      def authorize(action, target, auth),
        do: ExBuro.Resource.authorize(@resource, action, target, auth)

      def change(entity, attrs), do: ExBuro.Resource.change(@resource, entity, attrs)

      defoverridable get_many: 2,
                     get: 2,
                     count: 2,
                     contains: 3,
                     subscribe: 2,
                     unsubscribe: 1,
                     unsubscribe: 2,
                     create: 2,
                     update: 3,
                     delete: 2,
                     authorize: 3,
                     change: 2
    end
  end

  @doc false
  def __config__(module, opts, env) do
    opts = Keyword.validate!(opts, @options)
    schema = Keyword.fetch!(opts, :schema)
    Code.ensure_compiled!(schema)

    params =
      for {name, spec} <- Keyword.fetch!(opts, :params) do
        case spec do
          {kind, type} -> {name, kind, type}
          kind -> {name, kind, param_type(schema.__schema__(:type, name))}
        end
      end

    filters =
      for {name, filter} <- Keyword.get(opts, :filters, []) do
        if is_atom(filter), do: {name, Function.capture(module, filter, 2)}, else: {name, filter}
      end

    %{
      module: module,
      repo: Keyword.fetch!(opts, :repo),
      adapter: Keyword.fetch!(opts, :adapter),
      auth: Keyword.fetch!(opts, :auth),
      schema: schema,
      crud: Module.concat(module, Crud),
      query: Module.concat(module, Crud.Query),
      events: Module.concat(module, Events),
      name: Keyword.fetch!(opts, :name),
      topic_keys: Keyword.get(opts, :topic_keys, [:id]),
      order_by: Keyword.get(opts, :order_by),
      filters: filters,
      scope: Keyword.fetch!(opts, :scope),
      types: Map.new(params, fn {name, _kind, type} -> {name, type} end),
      required: for({name, :required, _type} <- params, do: name),
      either: for({name, :either, _type} <- params, do: name),
      permissions: permissions(Keyword.get(opts, :permissions, [])),
      where: [file: Path.relative_to_cwd(env.file), line: env.line]
    }
  end

  # The permission of each action; :write stands for create, update and delete.
  defp permissions(given) do
    for action <- @actions,
        permission = given[action] || (action != :read && given[:write]),
        into: %{},
        do: {action, permission}
  end

  defp param_type(:binary_id), do: Ecto.UUID

  defp param_type(nil),
    do: raise(ArgumentError, "a param that is not a schema field needs a type")

  defp param_type(type), do: type

  @doc false
  def __define__(config, env) do
    Module.create(
      config.query,
      quote do
        @moduledoc false
        def validate(params),
          do:
            ExBuro.Resource.validate_params(
              unquote(Macro.escape(Map.take(config, [:types, :required, :either]))),
              params
            )
      end,
      env
    )

    Module.create(
      config.crud,
      quote do
        @moduledoc false
        use Durc.Ecto,
          repo: unquote(config.repo),
          schema: unquote(config.schema),
          query: unquote(config.query),
          order_by: unquote(config.order_by),
          filters: unquote(Macro.escape(config.filters))
      end,
      env
    )

    Module.create(
      config.events,
      quote do
        @moduledoc false
        use Durc.Events,
          crud: unquote(config.crud),
          name: unquote(config.name),
          topic_keys: unquote(config.topic_keys),
          adapter: unquote(config.adapter)
      end,
      env
    )
  end

  @doc """
  Validates the params of a query of the resource of `config`: casts the
  allowed ones and checks the required ones.

  Returns `{:ok, map}` or `{:error, %Ecto.Changeset{}}`.
  """
  def validate_params(config, params) do
    types = Map.merge(config.types, %{offset: :integer, limit: :integer})

    {%{}, types}
    |> Ecto.Changeset.cast(Map.new(params), Map.keys(types))
    |> Ecto.Changeset.validate_required(config.required)
    |> validate_either(config.either)
    |> Ecto.Changeset.validate_number(:offset, greater_than_or_equal_to: 0)
    |> Ecto.Changeset.validate_number(:limit, greater_than_or_equal_to: 0)
    |> Ecto.Changeset.apply_action(:validate)
  end

  defp validate_either(changeset, []), do: changeset

  defp validate_either(changeset, [first | _] = either) do
    if Enum.any?(either, &Ecto.Changeset.get_change(changeset, &1)) do
      changeset
    else
      Ecto.Changeset.add_error(changeset, first, "can't be blank")
    end
  end

  @doc false
  def read(config, function, [params | _] = args, opts) do
    {auth, opts} = config.auth.pop!(opts)

    with :ok <- config.module.authorize(:read, params, auth) do
      config.events
      |> apply(function, args ++ [opts])
      |> ExBuro.Crud.do_map_result(location(config, function, length(args) + 1))
    end
  end

  @doc false
  def subscribe(config, params, opts) do
    {auth, _opts} = config.auth.pop!(opts)

    with :ok <- config.module.authorize(:read, params, auth) do
      config.events.subscribe(params)
    end
  end

  @doc """
  The `create/2` of a context: checks `auth:`, then writes.

  `write` replaces the write of the events module, for a context with rules
  of its own. It takes the attrs, the options for the CRUD module (with the
  actor under `:event`) and the auth, and returns what a CRUD module returns.
  """
  def create(config, attrs, opts, write \\ nil) do
    {auth, opts} = config.auth.pop!(opts)
    opts = put_actor(config, opts, auth)

    with :ok <- config.module.authorize(:create, attrs, auth) do
      if(write, do: write.(attrs, opts, auth), else: config.events.create(attrs, opts))
      |> map(config, :create, 2)
    end
  end

  @doc """
  The `update/3` of a context: reads the entity, checks `auth:` on it, then
  writes. `write` is as in `create/4`, with the entity as first argument.
  """
  def update(config, entity_or_id, attrs, opts, write \\ nil) do
    {auth, opts} = config.auth.pop!(opts)
    opts = put_actor(config, opts, auth)

    with {:ok, entity} <- fetch(config, entity_or_id, :update, 3),
         :ok <- config.module.authorize(:update, entity, auth) do
      if(write,
        do: write.(entity, attrs, opts, auth),
        else: config.events.update(entity, attrs, opts)
      )
      |> map(config, :update, 3)
    end
  end

  @doc """
  The `delete/2` of a context: reads the entity, checks `auth:` on it, then
  deletes. `write` takes the entity, the options and the auth.
  """
  def delete(config, entity_or_id, opts, write \\ nil) do
    {auth, opts} = config.auth.pop!(opts)
    opts = put_actor(config, opts, auth)

    with {:ok, entity} <- fetch(config, entity_or_id, :delete, 2),
         :ok <- config.module.authorize(:delete, entity, auth) do
      if(write, do: write.(entity, opts, auth), else: config.events.delete(entity, opts))
      |> map(config, :delete, 2)
    end
  end

  @doc """
  The default `change/2` of a context: the `changeset/2` of the schema, on
  `entity` or on a new one when it is `nil`.
  """
  def change(config, nil, attrs), do: change(config, struct(config.schema), attrs)
  def change(config, entity, attrs), do: config.schema.changeset(entity, attrs)

  @doc """
  The default `authorize/3` of a context: the `authorize/3` of the auth
  module, with the permission of `action` on the scope of `target` (the
  params of a read, the attrs of a create, the entity of an update or a
  delete).
  """
  def authorize(config, action, target, auth) do
    config.auth.authorize(auth, param(target, config.scope), config.permissions[action])
  end

  @doc """
  Reads `key` (an atom) from a map with atom or string keys, or from a
  struct.
  """
  def param(%{} = map, key) when is_atom(key) do
    case map do
      %{^key => value} -> value
      %{} -> Map.get(map, Atom.to_string(key))
    end
  end

  defp put_actor(config, opts, auth), do: Keyword.put(opts, :event, config.auth.event(auth))

  defp fetch(%{schema: schema}, %{__struct__: schema} = entity, _function, _arity),
    do: {:ok, entity}

  defp fetch(config, id, function, arity) do
    type = param_type(config.schema.__schema__(:type, :id))

    with {:ok, id} when id != nil <- Ecto.Type.cast(type, id),
         %{} = entity <- config.repo.get(config.schema, id) do
      {:ok, entity}
    else
      _not_found ->
        ExBuro.Crud.do_map_result({:error, :not_found}, location(config, function, arity))
    end
  end

  defp map(result, config, function, arity),
    do: ExBuro.Crud.do_map_result(result, location(config, function, arity))

  defp location(config, function, arity), do: {config.module, function, arity, config.where}
end
