defmodule MusicVoter.User do
  @enforce_keys [:name, :id]
  defstruct [:name, :id]

  @doc """
  Creates a user with the given `name`.

  Pass an existing `id` to keep the same identity across sign-ins (for
  example after a name change), so votes stay attached to the same person.
  """
  def new(name, id \\ nil) do
    %__MODULE__{name: String.trim(name), id: id || generate_id()}
  end

  def generate_id, do: Base.url_encode64(:crypto.strong_rand_bytes(12), padding: false)
end
