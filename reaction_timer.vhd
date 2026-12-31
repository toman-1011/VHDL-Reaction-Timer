library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity reaction_timer is
    port (
        clk_50m    : in  std_logic;
        rst_n      : in  std_logic;
        start_btn  : in  std_logic;
        react_btn  : in  std_logic;

        seg_data   : out std_logic_vector(6 downto 0);
        anode      : out std_logic_vector(3 downto 0);
        buzzer     : out std_logic
    );
end entity reaction_timer;

architecture rtl of reaction_timer is

    constant COMMON_CATHODE : boolean := false;
    constant PASSIVE_BUZZER : boolean := true;

    -- SIGNALS
    type state_type is (IDLE, WAIT_DELAY, MEASURE, SHOW_RESULT);
    signal state : state_type := IDLE;

    signal tick_1ms : std_logic;
    signal cnt_div  : integer range 0 to 49999 := 0;

    signal d0, d1, d2, d3 : integer range 0 to 9 := 0;

    signal delay_counter : integer range 0 to 3000 := 0;
    signal delay_target  : integer range 0 to 3000 := 1500;

    signal buzzer_en     : std_logic := '0';
    signal tone_counter  : integer range 0 to 24999 := 0;
    signal tone_toggle   : std_logic := '0';
    signal beep_duration : integer range 0 to 200 := 0;

    signal refresh_counter : integer range 0 to 49999 := 0;
    signal digit_scan      : unsigned(1 downto 0) := "00";
    signal current_digit   : integer range 0 to 9;

    signal start_sync, react_sync : std_logic;

    -- 7 SEGMENT DECODER
    -- seg_data(6)=A, (5)=B, (4)=C, (3)=D,
    -- (2)=E, (1)=F, (0)=G

    function get_seg(
        digit : integer;
        is_common_cathode : boolean
    ) return std_logic_vector is

        variable pattern : std_logic_vector(6 downto 0);

    begin
        case digit is
            when 0 => pattern := "1111110";
            when 1 => pattern := "0110000";
            when 2 => pattern := "1101101";
            when 3 => pattern := "1111001";
            when 4 => pattern := "0110011";
            when 5 => pattern := "1011011";
            when 6 => pattern := "1011111";
            when 7 => pattern := "1110000";
            when 8 => pattern := "1111111";
            when 9 => pattern := "1111011";
            when others => pattern := "0000000";
        end case;

        if not is_common_cathode then
            return not pattern;
        else
            return pattern;
        end if;
    end function;

begin

    start_sync <= not start_btn;
    react_sync <= not react_btn;

    -- 1. TICK GENERATOR

    process(clk_50m)
    begin
        if rising_edge(clk_50m) then
            if rst_n = '0' then
                cnt_div <= 0;
                tick_1ms <= '0';
            else
                if cnt_div = 49999 then
                    cnt_div <= 0;
                    tick_1ms <= '1';
                else
                    cnt_div <= cnt_div + 1;
                    tick_1ms <= '0';
                end if;
            end if;
        end if;
    end process;

    -- 2. MAIN STATE MACHINE

    process(clk_50m)
    begin
        if rising_edge(clk_50m) then
            if rst_n = '0' then
                state <= IDLE;
                d3 <= 0;
                d2 <= 0;
                d1 <= 0;
                d0 <= 0;
                delay_counter <= 0;
                buzzer_en <= '0';
                beep_duration <= 0;

            else
                case state is

                    when IDLE =>
                        buzzer_en <= '0';
                        d3 <= 0;
                        d2 <= 0;
                        d1 <= 0;
                        d0 <= 0;
                        delay_counter <= 0;

                        if start_sync = '1' then
                            state <= WAIT_DELAY;
                        end if;

                    when WAIT_DELAY =>
                        if tick_1ms = '1' then
                            if delay_counter >= delay_target then
                                state <= MEASURE;
                                buzzer_en <= '1';
                                beep_duration <= 0;
                            else
                                delay_counter <= delay_counter + 1;
                            end if;
                        end if;

                    when MEASURE =>

                        if tick_1ms = '1' then
                            if beep_duration < 200 then
                                beep_duration <= beep_duration + 1;
                            else
                                buzzer_en <= '0';
                            end if;
                        end if;

                        if react_sync = '1' then
                            state <= SHOW_RESULT;
                            buzzer_en <= '0';

                        elsif tick_1ms = '1' then

                            if d0 = 9 then
                                d0 <= 0;

                                if d1 = 9 then
                                    d1 <= 0;

                                    if d2 = 9 then
                                        d2 <= 0;

                                        if d3 = 9 then
                                            state <= SHOW_RESULT;
                                        else
                                            d3 <= d3 + 1;
                                        end if;

                                    else
                                        d2 <= d2 + 1;
                                    end if;

                                else
                                    d1 <= d1 + 1;
                                end if;

                            else
                                d0 <= d0 + 1;
                            end if;

                        end if;

                    when SHOW_RESULT =>
                        buzzer_en <= '0';

                        if start_sync = '1' then
                            state <= IDLE;
                        end if;

                end case;
            end if;
        end if;
    end process;

    -- 3. BUZZER

    process(clk_50m)
    begin
        if rising_edge(clk_50m) then

            if rst_n = '0' then
                tone_counter <= 0;
                tone_toggle <= '0';

            else
                if buzzer_en = '1' then

                    if PASSIVE_BUZZER then

                        if tone_counter >= 24999 then
                            tone_counter <= 0;
                            tone_toggle <= not tone_toggle;
                        else
                            tone_counter <= tone_counter + 1;
                        end if;

                    else
                        tone_toggle <= '1';
                    end if;

                else
                    tone_counter <= 0;
                    tone_toggle <= '0';
                end if;
            end if;

        end if;
    end process;

    buzzer <= tone_toggle;

    -- 4. DISPLAY MUX

    process(clk_50m)
    begin
        if rising_edge(clk_50m) then

            if refresh_counter = 49999 then
                refresh_counter <= 0;
                digit_scan <= digit_scan + 1;
            else
                refresh_counter <= refresh_counter + 1;
            end if;

        end if;
    end process;

    process(digit_scan, d0, d1, d2, d3)
    begin

        case digit_scan is
            when "00" => current_digit <= d0;
            when "01" => current_digit <= d1;
            when "10" => current_digit <= d2;
            when "11" => current_digit <= d3;
            when others => current_digit <= 0;
        end case;

        if COMMON_CATHODE then

            case digit_scan is
                when "00" => anode <= "0001";
                when "01" => anode <= "0010";
                when "10" => anode <= "0100";
                when "11" => anode <= "1000";
                when others => anode <= "0000";
            end case;

        else

            case digit_scan is
                when "00" => anode <= "1110";
                when "01" => anode <= "1101";
                when "10" => anode <= "1011";
                when "11" => anode <= "0111";
                when others => anode <= "1111";
            end case;

        end if;

    end process;

    seg_data <= get_seg(current_digit, COMMON_CATHODE);

end architecture rtl;
