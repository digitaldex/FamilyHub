defmodule FamilyHubWeb do
  @moduledoc false
  def live do
    quote do
      use Phoenix.LiveView, layout: {FamilyHubWeb.Bausteine, :rahmen}
      import FamilyHubWeb.Bausteine
    end
  end

  def controller do
    quote do
      use Phoenix.Controller, formats: []
      import Plug.Conn
      import FamilyHubWeb.Bausteine
    end
  end

  defmacro __using__(art), do: apply(__MODULE__, art, [])
end

defmodule FamilyHubWeb.Fehler do
  @moduledoc false
  def render(vorlage, _) do
    text = Phoenix.Controller.status_message_from_template(vorlage)
    if String.ends_with?(vorlage, ".json"), do: %{fehler: text}, else: text
  end
end
