defmodule ExBuro.Resource do
  @moduledoc """
  One `use` gives a resource its CRUD module, its events and the functions
  of its context.

      defmodule MyApp.Rules do
        use ExBuro.Resource,
          repo: MyApp.Repo,
          auth: {MyApp.Auth, permissions: [read: :rule_read, write: :rule_write]},
          events: {ExBuro.Events.PubSub, pubsub: MyApp.PubSub},
          schema: MyApp.Rules.Rule,
          name: "Rule",
          topic_keys: [:id, :bot_id],
          params: [bot_id: :required],
          order_by: [asc: :inserted_at, asc: :id]
      end

  It defines `MyApp.Rules.Crud` (`Durc.Ecto`) and `MyApp.Rules.Crud.Query`
  (the allowed params), and in the context `get_many/2`, `get/2`, `count/2`,
  `contains/3`, `create/2`, `update/3`, `delete/2`, `subscribe/2`,
  `unsubscribe/2`, `notify/3` (`ExBuro.Events.notify/4` of the resource),
  `authorize/3` and `change/2` (the changeset of an entity, or of a new one
  for `nil`, for a form). Every one can be overridden.

  A write sends its `ExBuro.Events.Event` when it succeeds.

  ## Options

    * `:repo` - the Ecto repo. Required.
    * `:auth` - the module that handles the `auth:` option of the functions,
      an `ExBuro.Resource.Auth`, or `{module, opts}`: `opts` is given as it
      is to its `authorize/4`. Required.
    * `:events` - the module that carries the events, an `ExBuro.Events`,
      or `{module, opts}`: `opts` is given as it is to its functions.
      Required.
    * `:schema` - the Ecto schema, with a `changeset/2`. Required.
    * `:name` - the name of the resource in the topics. Required.
    * `:topic_keys` - the fields that build the topics, a list of
      `t:ExBuro.Events.Topics.key/0`. Defaults to `[:id]`.
    * `:params` - the params of a query: `name: :required`,
      `name: :optional`, or `name: :either` (at least one of the `:either`
      params must be given). The type is the one of the schema field; for a
      param that is not a field, `name: {kind, type}`. `offset` and `limit`
      are always allowed. Required.
    * `:order_by` - as in `Durc.Ecto`.
    * `:filters` - as in `Durc.Ecto`; a function name is a function of the
      context.

  ## The `auth:` option

  Every context function takes it, and raises without it. The auth module
  tells what it may be, checks it on a validated value, and gives the
  options of the event of a write. The value is always a struct:

    * a read, a subscription - the params, validated: a
      `MyApp.Rules.Crud.Query`. Invalid params are an error before the check.
    * a create - the entity to create: a new one with the changes of the
      changeset, valid or not. The errors of the changeset come after the
      check.
    * an update - the entity, then the entity with the changes of the
      changeset: both must pass.
    * a delete - the entity.

  The changeset is the one of `change/2`, or of the `:changeset` option as
  in `Durc.Ecto`. A create writes it; an update writes the attrs, on the
  row the CRUD module reads again.

  The other options go to the CRUD module.

  ## Returned values

  The ones of `Durc.Crud`, with every error as an `ExBuro.Errors.Error`.
  """

  @options [
    :repo,
    :events,
    :auth,
    :schema,
    :name,
    :topic_keys,
    :params,
    :order_by,
    :filters
  ]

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
      def unsubscribe(params, _opts \\ []), do: ExBuro.Resource.unsubscribe(@resource, params)

      def notify(result, action, opts \\ []),
        do: ExBuro.Events.notify(result, __MODULE__, action, opts)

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
                     notify: 2,
                     notify: 3,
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

    {auth, auth_opts} = module_and_opts(Keyword.fetch!(opts, :auth))
    {events, events_opts} = module_and_opts(Keyword.fetch!(opts, :events))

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
      events: events,
      events_opts: events_opts,
      auth: auth,
      auth_opts: auth_opts,
      schema: schema,
      crud: Module.concat(module, Crud),
      query: Module.concat(module, Crud.Query),
      name: Keyword.fetch!(opts, :name),
      topic_keys: Keyword.get(opts, :topic_keys, [:id]),
      order_by: Keyword.get(opts, :order_by),
      filters: filters,
      types: Map.new(params, fn {name, _kind, type} -> {name, type} end),
      required: for({name, :required, _type} <- params, do: name),
      either: for({name, :either, _type} <- params, do: name),
      where: [file: Path.relative_to_cwd(env.file), line: env.line]
    }
  end

  defp module_and_opts({module, opts}), do: {module, opts}
  defp module_and_opts(module), do: {module, []}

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
        defstruct unquote(Enum.uniq(Map.keys(config.types) ++ [:offset, :limit]))

        def validate(%__MODULE__{} = query), do: {:ok, query}

        def validate(params),
          do:
            ExBuro.Resource.validate_params(
              unquote(Macro.escape(Map.take(config, [:query, :types, :required, :either]))),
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
  end

  @doc """
  Validates the params of a query of the resource of `config`: casts the
  allowed ones and checks the required ones. A param with the value `:any`
  is kept as it is.

  Returns `{:ok, query}`, a struct of the query module, or
  `{:error, %Ecto.Changeset{}}`.
  """
  def validate_params(config, params) do
    types = Map.merge(config.types, %{offset: :integer, limit: :integer})
    params = Map.new(params)
    any = for {key, :any} <- params, is_atom(key), is_map_key(types, key), do: key

    {struct(config.query), types}
    |> Ecto.Changeset.cast(Map.drop(params, any), Map.keys(types))
    |> Ecto.Changeset.validate_required(config.required -- any)
    |> validate_either(config.either, any)
    |> Ecto.Changeset.validate_number(:offset, greater_than_or_equal_to: 0)
    |> Ecto.Changeset.validate_number(:limit, greater_than_or_equal_to: 0)
    |> Ecto.Changeset.apply_action(:validate)
    |> case do
      {:ok, query} -> {:ok, struct(query, Map.new(any, &{&1, :any}))}
      error -> error
    end
  end

  defp validate_either(changeset, [], _any), do: changeset

  defp validate_either(changeset, [first | _] = either, any) do
    if Enum.any?(either, &(&1 in any or Ecto.Changeset.get_change(changeset, &1))) do
      changeset
    else
      Ecto.Changeset.add_error(changeset, first, "can't be blank")
    end
  end

  @doc false
  def read(config, function, [params | rest] = args, opts) do
    {auth, opts} = config.auth.pop!(opts)
    location = location(config, function, length(args) + 1)

    with {:ok, query} <- validate(config, params, location),
         :ok <- config.module.authorize(:read, query, auth) do
      config.crud
      |> apply(function, [query | rest] ++ [opts])
      |> ExBuro.Crud.do_map_result(location)
    end
  end

  @doc false
  def subscribe(config, params, opts) do
    {auth, _opts} = config.auth.pop!(opts)

    with {:ok, query} <- validate(config, params, location(config, :subscribe, 2)),
         :ok <- config.module.authorize(:read, query, auth) do
      ExBuro.Events.subscribe(config.module, query)
    end
  end

  @doc false
  def unsubscribe(config, params) do
    case config.query.validate(params) do
      {:ok, query} -> ExBuro.Events.unsubscribe(config.module, query)
      {:error, _changeset} -> :ok
    end
  end

  defp validate(config, params, location),
    do: params |> config.query.validate() |> ExBuro.Crud.do_map_result(location)

  @doc """
  The `create/2` of a context: checks `auth:` on the entity to create,
  writes its changeset with the CRUD module, then sends the event.

  `write` replaces the write and its event, for a context with rules of its
  own. It takes the attrs, the options for the CRUD module and the auth,
  and returns what a CRUD module returns.
  """
  def create(config, attrs, opts, write \\ nil) do
    {auth, opts} = config.auth.pop!(opts)
    changeset = changeset(config, nil, attrs, opts)

    with :ok <- authorize_changes(config, :create, changeset, auth) do
      if(write,
        do: write.(attrs, opts, auth),
        else: changeset |> config.crud.create(opts) |> notify(config, :create, auth)
      )
      |> map(config, :create, 2)
    end
  end

  @doc """
  The `update/3` of a context: reads the entity, checks `auth:` on it and
  on what it becomes, writes the attrs, then sends the event. `write` is as
  in `create/4`, with the entity as first argument.

  The CRUD module reads the row again and builds the changeset on it: a
  given entity can be stale.
  """
  def update(config, entity_or_id, attrs, opts, write \\ nil) do
    {auth, opts} = config.auth.pop!(opts)

    with {:ok, entity} <- fetch(config, entity_or_id, :update, 3),
         :ok <- config.module.authorize(:update, entity, auth),
         changeset = changeset(config, entity, attrs, opts),
         :ok <- authorize_changes(config, :update, changeset, auth) do
      if(write,
        do: write.(entity, attrs, opts, auth),
        else: entity |> config.crud.update(attrs, opts) |> notify(config, :update, auth)
      )
      |> map(config, :update, 3)
    end
  end

  @doc """
  The `delete/2` of a context: reads the entity, checks `auth:` on it,
  deletes, then sends the event. `write` takes the entity, the options and
  the auth.
  """
  def delete(config, entity_or_id, opts, write \\ nil) do
    {auth, opts} = config.auth.pop!(opts)

    with {:ok, entity} <- fetch(config, entity_or_id, :delete, 2),
         :ok <- config.module.authorize(:delete, entity, auth) do
      if(write,
        do: write.(entity, opts, auth),
        else: entity |> config.crud.delete(opts) |> notify(config, :delete, auth)
      )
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
  The default `authorize/3` of a context: the `authorize/4` of the auth
  module, with `action` (`:read`, `:create`, `:update` or `:delete`),
  `target` (the query struct of a read, the entity of a write) and the
  options of the auth module.
  """
  def authorize(config, action, target, auth) do
    config.auth.authorize(auth, action, target, config.auth_opts)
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

  # The changeset of the :changeset option, as in Durc.Ecto, or of change/2.
  defp changeset(config, entity, attrs, opts) do
    case Keyword.get(opts, :changeset) do
      nil -> config.module.change(entity, attrs)
      fun when is_function(fun, 2) -> fun.(entity || struct(config.schema), attrs)
      name -> apply(config.schema, name, [entity || struct(config.schema), attrs])
    end
  end

  # Checks the entity with the changes of the changeset, valid or not.
  defp authorize_changes(_config, :update, %{changes: changes}, _auth) when changes == %{},
    do: :ok

  defp authorize_changes(config, action, changeset, auth),
    do: config.module.authorize(action, Ecto.Changeset.apply_changes(changeset), auth)

  defp notify(result, config, action, auth),
    do: config.module.notify(result, action, config.auth.event(auth))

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
