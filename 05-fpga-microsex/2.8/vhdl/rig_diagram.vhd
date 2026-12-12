library ieee;
use ieee.std_logic_1164.all;

package rig_diagram is
  function rig_pixel(x, y, disc_y : integer; disc_valid, ref_valid : std_logic)
    return std_logic_vector;
end package;

package body rig_diagram is
  function box(x, y, left, top, right, bottom : integer) return boolean is
  begin
    return x >= left and x <= right and y >= top and y <= bottom;
  end function;

  function rig_pixel(x, y, disc_y : integer; disc_valid, ref_valid : std_logic)
    return std_logic_vector is
    variable ink : std_logic_vector(23 downto 0) := x"121E2C";
    variable disc_dy : integer;
  begin
    if x=32 or x=527 or y=112 or y=607 then ink:=x"324760";end if;
    -- Timber stand and horizontal support.
    if box(x,y,106,184,145,531) or box(x,y,106,184,337,221) or
       box(x,y,78,517,452,553) then ink:=x"966941";end if;
    if box(x,y,106,184,132,517) or box(x,y,106,184,337,204) or
       box(x,y,78,517,452,537) then ink:=x"C89259";end if;
    if box(x,y,113,184,117,517) or box(x,y,139,194,331,196) or
       box(x,y,84,525,444,527) then ink:=x"D3A66A";end if;
    if box(x,y,115,192,124,201) or box(x,y,115,505,124,514) or
       box(x,y,312,191,321,200) then ink:=x"BBC8D4";end if;

    -- Blue winding, end caps and visible pole face.
    if box(x,y,247,221,275,351) then ink:=x"899CAC";end if;
    if box(x,y,216,231,306,335) then
      ink:=x"285BC5";
      if x<240 then ink:=x"4178DD";elsif x>289 then ink:=x"1D3E8E";end if;
      if y mod 8<2 then ink:=x"5286EF";end if;
    end if;
    if box(x,y,208,227,314,232) or box(x,y,208,335,314,341) then ink:=x"74A5ED";end if;

    -- The dotted reference and the Hall package are fixed to the support.
    if box(x,y,191,409,405,410) and x mod 16<8 and ref_valid='1' then ink:=x"FFC577";end if;
    if box(x,y,363,417,378,517) or box(x,y,363,417,420,425) then ink:=x"A77A4D";end if;
    if box(x,y,406,393,428,415) then ink:=x"72899F";end if;
    if box(x,y,409,394,425,411) then ink:=x"253746";end if;
    if box(x,y,409,394,425,397) then ink:=x"8DF3CB";end if;
    if box(x,y,427,398,491,400) or box(x,y,489,398,491,474) then ink:=x"FD7B83";end if;
    if box(x,y,427,404,483,406) or box(x,y,481,404,483,474) then ink:=x"F1F4ED";end if;
    if box(x,y,427,410,475,412) or box(x,y,473,410,475,474) then ink:=x"74879E";end if;

    -- Disc height is a diagram of the deviation in ADC counts.
    disc_dy:=y-disc_y;
    if disc_valid='1' and abs(x-261)<=44 and abs(disc_dy)<=9 and abs(x-261)+5*abs(disc_dy)<=70 then
      if disc_dy>4 then ink:=x"7B94A9";else ink:=x"DAEFFA";end if;
    end if;
    return ink;
  end function;
end package body;
