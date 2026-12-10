-- Error codes raised by the bank API. Callers can catch the named exceptions.
create or replace package bank_err as
  c_not_found           constant pls_integer := -20001;
  c_insufficient_funds  constant pls_integer := -20002;
  c_account_not_open    constant pls_integer := -20003;
  c_invalid_amount      constant pls_integer := -20004;
  c_currency_mismatch   constant pls_integer := -20005;
  c_invalid_state       constant pls_integer := -20006;

  not_found           exception; pragma exception_init(not_found,          -20001);
  insufficient_funds  exception; pragma exception_init(insufficient_funds, -20002);
  account_not_open    exception; pragma exception_init(account_not_open,   -20003);
  invalid_amount      exception; pragma exception_init(invalid_amount,     -20004);
  currency_mismatch   exception; pragma exception_init(currency_mismatch,  -20005);
  invalid_state       exception; pragma exception_init(invalid_state,      -20006);
end bank_err;
/
