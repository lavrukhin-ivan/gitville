create or replace package body bank_account_pkg as

  function open_customer(p_person_id in number) return number is
    l_customer_id customer.customer_id%type;
    l_cnt         pls_integer;
  begin
    l_customer_id := find_customer(p_person_id);
    if l_customer_id is not null then
      return l_customer_id;
    end if;

    select count(*) into l_cnt
      from gv_city.person
     where person_id = p_person_id and status = 'ACTIVE';
    if l_cnt = 0 then
      raise_application_error(bank_err.c_not_found, 'No active citizen with id ' || p_person_id);
    end if;

    insert into customer (person_id) values (p_person_id)
    returning customer_id into l_customer_id;
    return l_customer_id;
  end open_customer;

  function find_customer(p_person_id in number) return number is
    l_customer_id customer.customer_id%type;
  begin
    select customer_id into l_customer_id from customer where person_id = p_person_id;
    return l_customer_id;
  exception
    when no_data_found then
      return null;
  end find_customer;

  function open_account(p_customer_id  in number,
                        p_account_type in varchar2 default 'CURRENT',
                        p_currency     in varchar2 default 'GVD') return number is
    l_status     customer.status%type;
    l_account_id account.account_id%type;
  begin
    if p_account_type not in ('CURRENT', 'SAVINGS') then
      raise_application_error(bank_err.c_invalid_state, 'Customers can open CURRENT or SAVINGS accounts only');
    end if;

    begin
      select status into l_status from customer where customer_id = p_customer_id;
    exception
      when no_data_found then
        raise_application_error(bank_err.c_not_found, 'No customer with id ' || p_customer_id);
    end;
    if l_status != 'ACTIVE' then
      raise_application_error(bank_err.c_invalid_state, 'Customer ' || p_customer_id || ' is ' || l_status);
    end if;

    insert into account (account_no, customer_id, account_type, currency)
    values ('GV' || to_char(account_no_seq.nextval, 'FM0000000000'), p_customer_id, p_account_type, upper(p_currency))
    returning account_id into l_account_id;
    return l_account_id;
  end open_account;

  function find_account(p_person_id    in number,
                        p_account_type in varchar2 default 'CURRENT') return number is
    l_account_id account.account_id%type;
  begin
    select a.account_id into l_account_id
      from account a
      join customer c on c.customer_id = a.customer_id
     where c.person_id = p_person_id
       and a.account_type = p_account_type
       and a.status = 'OPEN'
     order by a.opened_at, a.account_id
     fetch first 1 row only;
    return l_account_id;
  exception
    when no_data_found then
      return null;
  end find_account;

  function balance(p_account_id in number) return number is
    l_balance account.balance%type;
  begin
    select balance into l_balance from account where account_id = p_account_id;
    return l_balance;
  exception
    when no_data_found then
      raise_application_error(bank_err.c_not_found, 'No account with id ' || p_account_id);
  end balance;

  -- Locks the account and moves it from one status to another.
  procedure change_status(p_account_id in number, p_from in varchar2, p_to in varchar2) is
    l_status  account.status%type;
    l_type    account.account_type%type;
    l_balance account.balance%type;
  begin
    begin
      select status, account_type, balance into l_status, l_type, l_balance
        from account where account_id = p_account_id
         for update;
    exception
      when no_data_found then
        raise_application_error(bank_err.c_not_found, 'No account with id ' || p_account_id);
    end;

    if l_type = 'INTERNAL' then
      raise_application_error(bank_err.c_invalid_state, 'Internal accounts cannot change status');
    end if;
    if instr(',' || p_from || ',', ',' || l_status || ',') = 0 then
      raise_application_error(bank_err.c_invalid_state,
        'Account ' || p_account_id || ' is ' || l_status || ', expected ' || p_from);
    end if;
    if p_to = 'CLOSED' and l_balance != 0 then
      raise_application_error(bank_err.c_invalid_state,
        'Account ' || p_account_id || ' still holds ' || l_balance || ', empty it before closing');
    end if;

    update account
       set status    = p_to,
           closed_at = case when p_to = 'CLOSED' then systimestamp end
     where account_id = p_account_id;
  end change_status;

  procedure freeze_account(p_account_id in number) is
  begin
    change_status(p_account_id, 'OPEN', 'FROZEN');
  end freeze_account;

  procedure unfreeze_account(p_account_id in number) is
  begin
    change_status(p_account_id, 'FROZEN', 'OPEN');
  end unfreeze_account;

  procedure close_account(p_account_id in number) is
  begin
    change_status(p_account_id, 'OPEN,FROZEN', 'CLOSED');
  end close_account;

  function internal_account(p_account_no in varchar2) return number is
    l_account_id account.account_id%type;
  begin
    select account_id into l_account_id
      from account
     where account_no = p_account_no and account_type = 'INTERNAL';
    return l_account_id;
  exception
    when no_data_found then
      raise_application_error(bank_err.c_not_found, 'No internal account ' || p_account_no);
  end internal_account;

end bank_account_pkg;
/
