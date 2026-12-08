defmodule GiocciPicoExample do
  @moduledoc """
  Documentation for `GiocciPicoExample`.
  """

  @compile {:no_warn_undefined, [:esp, :network]}

  @relay_name "giocci_relay"
  @client_name "giocci_pico_example"

  @wifi_ssid (case System.get_env("WIFI_SSID") do
                val when val in [nil, ""] ->
                  Mix.Shell.IO.info("Wi-Fi SSID will be read from ESP NVS")
                  nil

                ssid ->
                  Mix.Shell.IO.info("Wi-Fi SSID is embedded in the .avm file")
                  ssid
              end)

  @wifi_pass (case System.get_env("WIFI_PASSWORD") do
                val when val in [nil, ""] ->
                  Mix.Shell.IO.info("Wi-Fi password will be read from ESP NVS")
                  nil

                pass ->
                  Mix.Shell.IO.info("Wi-Fi password is embedded in the .avm file")
                  pass
              end)

  @zenohd_connect_endpoints (case System.get_env("ZENOHD_CONNECT_ENDPOINTS") do
                               endpoints when endpoints in [nil, ""] ->
                                 Mix.Shell.IO.error(
                                   "ZENOHD_CONNECT_ENDPOINTS environment variable must be set (e.g. tcp/192.168.0.95:7447)"
                                 )

                                 []

                               endpoints ->
                                 endpoints =
                                   endpoints
                                   |> String.split(",", trim: true)
                                   |> Enum.map(&String.trim/1)
                                   |> Enum.reject(&(&1 == ""))

                                 case endpoints do
                                   [endpoint] ->
                                     Mix.Shell.IO.info(
                                       "ZENOHD_CONNECT_ENDPOINTS is embedded in the .avm file"
                                     )

                                     [endpoint]

                                   [_first, _second | _rest] ->
                                     Mix.raise(
                                       "ZENOHD_CONNECT_ENDPOINTS must contain exactly one endpoint"
                                     )

                                   [] ->
                                     []
                                 end
                             end)

  @doc """
  """
  def start do
    IO.puts("""
    =========================
    This is GiocciPicoExample
    =========================
    """)

    # Run these once to persist your Wi-Fi SSID and password to NVS.
    # :esp.nvs_put_binary(:atomvm, :sta_ssid, "SSID")
    # :esp.nvs_put_binary(:atomvm, :sta_psk, "Password")

    # Connect to Wi-Fi
    {:ok, ssid} =
      if is_nil(@wifi_ssid) do
        IO.puts("Fetching Wi-Fi SSID from ESP NVS...")
        :esp.nvs_fetch_binary(:atomvm, :sta_ssid)
      else
        {:ok, @wifi_ssid}
      end

    {:ok, psk} =
      if is_nil(@wifi_pass) do
        IO.puts("Fetching Wi-Fi password from ESP NVS...")
        :esp.nvs_fetch_binary(:atomvm, :sta_psk)
      else
        {:ok, @wifi_pass}
      end

    :ok = connect_wifi(ssid, psk)

    # Prepare ZenohexPico
    {:ok, config} = ZenohexPico.Config.default()

    config =
      case @zenohd_connect_endpoints do
        [] ->
          IO.puts("ZENOHD_CONNECT_ENDPOINTS is not set (must be set at compile-time)")
          config

        [endpoint] ->
          {:ok, config} = ZenohexPico.Config.insert(config, :connect, endpoint)
          config
      end

    # Start GiocciPico
    children = [
      {GiocciPico, zenohex_pico_config: config, client_name: @client_name, key_prefix: ""}
      # Add your other GenServers and supervisors
    ]

    {:ok, _pid} = Supervisor.start_link(children, strategy: :one_for_one)

    # Call each function below
    :ok = GiocciPico.register_client(@relay_name)

    :ok = GiocciPico.save_module(@relay_name, GiocciPicoExample.BasicCalc)

    5 = GiocciPico.exec_func(@relay_name, {GiocciPicoExample.BasicCalc, :add, [2, 3]})
    6 = GiocciPico.exec_func(@relay_name, {GiocciPicoExample.BasicCalc, :multiply, [2, 3]})
    8.0 = GiocciPico.exec_func(@relay_name, {GiocciPicoExample.BasicCalc, :power, [2, 3]})
    5 = GiocciPico.exec_func(@relay_name, {GiocciPicoExample.BasicCalc, :fib, [5]})

    :ok = GiocciPico.unregister_client(@relay_name)

    :ok
  end

  defp connect_wifi(ssid, psk, pid \\ self()) do
    {:ok, _} =
      :network.start_link(
        sta: [
          ssid: ssid,
          psk: psk,
          connected: fn -> IO.puts("WiFi connected!") end,
          got_ip: fn _info -> send(pid, :got_ip) end,
          disconnected: fn -> IO.puts("WiFi disconnected") end
        ]
      )

    IO.puts("Waiting for WiFi...")

    receive do
      :got_ip -> :ok
    end
  end
end
