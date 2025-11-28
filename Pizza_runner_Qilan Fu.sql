/* Perform data cleaning for table customer_orders */
UPDATE pizza_runner.customer_orders
SET exclusions = Null
WHERE exclusions = '' OR exclusions is NULL OR exclusions = 'null';

UPDATE pizza_runner.customer_orders
SET extras = Null
WHERE extras = '' OR extras is NULL OR extras = 'null';

SELECT * FROM pizza_runner.customer_orders;

-- Cleaning runner_orders table
UPDATE pizza_runner.runner_orders
SET pickup_time= Null
WHERE pickup_time= 'null';

UPDATE pizza_runner.runner_orders
SET distance=REPLACE(distance, 'km', '')
WHERE distance LIKE '%km%';

UPDATE pizza_runner.runner_orders
SET distance= Null
WHERE distance ='null';

UPDATE pizza_runner.runner_orders
SET duration = REPLACE(
        REPLACE(
            REPLACE(duration, 'minutes', ''), 
        'mins', ''),                          
    'minute', '')
WHERE duration LIKE '%min%';

UPDATE pizza_runner.runner_orders
SET duration = NULL
WHERE duration = 'null';

UPDATE pizza_runner.runner_orders
SET cancellation = NULL
WHERE cancellation = '' OR cancellation IS NULL OR cancellation = 'null';

ALTER TABLE pizza_runner.runner_orders
ALTER COLUMN duration INTEGER;

-- Change distance to a FLOAT or DECIMAL (since it can have decimals)
ALTER TABLE pizza_runner.runner_orders
ALTER COLUMN distance FLOAT;

-- Change pickup_time to DATETIME
ALTER TABLE pizza_runner.runner_orders
ALTER COLUMN pickup_time DATETIME;

SELECT * FROM pizza_runner.runner_orders;

ALTER TABLE pizza_runner.pizza_names
ALTER COLUMN pizza_name VARCHAR(MAX)

ALTER TABLE pizza_runner.pizza_toppings
ALTER COLUMN topping_name VARCHAR(MAX)

-- Cleaning pizza_recipes table
CREATE TABLE pizza_runner.pizza_recipes_normalized (pizza_id INTEGER, topping_id INTEGER);
INSERT INTO pizza_runner.pizza_recipes_normalized (pizza_id, topping_id)
SELECT 
    p.pizza_id,
    CAST(TRIM(value) AS INTEGER) AS topping_id
FROM 
    pizza_runner.pizza_recipes AS p  
    CROSS APPLY STRING_SPLIT(CAST(p.toppings AS VARCHAR(MAX)), ',');

SELECT * FROM pizza_runner.pizza_recipes_normalized;

--A. Pizza Metrics
--1.How many pizzas were ordered?
SELECT COUNT(c.pizza_id) as total_order_num
FROM pizza_runner.customer_orders AS c
JOIN pizza_runner.runner_orders AS ro
ON c.order_id =ro.order_id
WHERE ro.cancellation IS Null;

--2.How many unique customer orders were made?
SELECT COUNT(DISTINCT customer_id) AS unique_customer
FROM pizza_runner.customer_orders;

--3.How many successful orders were delivered by each runner?
SELECT runner_id, COUNT(pickup_time) AS successful_orders
FROM pizza_runner.runner_orders
WHERE pickup_time IS NOT Null
GROUP BY runner_id;

--4. How many of each type of pizza was delivered?
SELECT c.pizza_id, COUNT(pickup_time) AS successful_delived
FROM pizza_runner.customer_orders AS c
JOIN pizza_runner.runner_orders AS ro
ON c.order_id = ro.order_id
WHERE ro.pickup_time IS NOT Null
GROUP BY c.pizza_id;

--5.How many Vegetarian and Meatlovers were ordered by each customer?
SELECT c.customer_id, n.pizza_name, COUNT(order_id) as total_order
FROM pizza_runner.customer_orders AS c
JOIN pizza_runner.pizza_names AS n
ON c.pizza_id=n.pizza_id
GROUP BY c.customer_id, n.pizza_name ;

--6.What was the maximum number of pizzas delivered in a single order?
SELECT TOP 1 COUNT(c.order_id) as number_of_pizzas
FROM pizza_runner.customer_orders AS c
JOIN pizza_runner.runner_orders AS ro
ON c.order_id =ro.order_id
WHERE ro.pickup_time IS NOT Null
GROUP BY c.order_id
ORDER BY number_of_pizzas DESC;

--7.For each customer, how many delivered pizzas had at least 1 change and how many had no changes?
-- Method 1 using two CTEs to represent nochange and at least 1 change, then full join them 
WITH nochange AS(SELECT c.customer_id, COUNT(c.pizza_id) as pizzas_num_no_change
FROM pizza_runner.customer_orders AS c
JOIN pizza_runner.runner_orders AS ro
ON c.order_id =ro.order_id
WHERE ro.pickup_time IS NOT Null AND c.extras IS Null AND c.exclusions IS Null
GROUP BY c.customer_id),

atleast_1change AS(SELECT c.customer_id, COUNT(c.pizza_id) as pizzas_num_atleast_1change
FROM pizza_runner.customer_orders AS c
JOIN pizza_runner.runner_orders AS ro
ON c.order_id =ro.order_id
WHERE ro.pickup_time IS NOT Null AND (c.extras IS NOT Null OR c.exclusions IS NOT Null)
GROUP BY c.customer_id)

SELECT COALESCE(nochange.customer_id, atleast_1change.customer_id) AS customer_id, nochange.pizzas_num_no_change, atleast_1change.pizzas_num_atleast_1change
FROM nochange FULL JOIN atleast_1change
ON nochange.customer_id=atleast_1change.customer_id
ORDER BY customer_id
;

--Method 2 using two case when to sum the pizza_id
SELECT c.customer_id,
SUM(CASE WHEN c.extras IS Null AND c.exclusions IS Null THEN 1 ELSE 0 END)AS pizzas_num_nochange,
SUM(CASE WHEN c.extras IS NOT Null OR c.exclusions IS NOT Null THEN 1 ELSE 0 END) AS pizzas_num_atleast_1change
FROM pizza_runner.customer_orders AS c
JOIN pizza_runner.runner_orders AS ro
ON c.order_id =ro.order_id
WHERE ro.pickup_time IS NOT Null
GROUP BY c.customer_id
ORDER BY c.customer_id;
-- Personally I like method 2. SHORTER CODES

--8.How many pizzas were delivered that had both exclusions and extras?
SELECT c.customer_id, COUNT(c.pizza_id) as pizzas_num_changed
FROM pizza_runner.customer_orders AS c
JOIN pizza_runner.runner_orders AS ro
ON c.order_id =ro.order_id
WHERE ro.pickup_time IS NOT Null AND (c.extras IS NOT Null AND c.exclusions IS NOT Null)
GROUP BY c.customer_id;

--9.What was the total volume of pizzas ordered for each hour of the day?
SELECT DATEPART(Hour, order_time) as order_hour, Count(pizza_id) as total_volume
FROM pizza_runner.customer_orders
GROUP by DATEPART(Hour, order_time)
Order by total_volume DESC;

--10.What was the volume of orders for each day of the week?
SELECT DATENAME(weekday, order_time) as order_day, Count(pizza_id) as total_volume
FROM pizza_runner.customer_orders
GROUP by DATENAME(weekday, order_time)
Order by total_volume DESC;

/*B. Runner and Customer Experience */
--1.How many runners signed up for each 1 week period? (i.e. week starts 2021-01-01)
SELECT COUNT(runner_id) as runner_num_per_week
FROM pizza_runner.runners
GROUP BY DATEPART(wk, registration_date);

--2. What was the average time in minutes it took for each runner to arrive at the Pizza Runner HQ to pickup the order?
SELECT AVG(DATEDIFF(minute, c.order_time, ro.pickup_time)) AS avg_arrive_time
FROM  pizza_runner.customer_orders AS c
JOIN pizza_runner.runner_orders AS ro
ON c.order_id =ro.order_id;

--3. Is there any relationship between the number of pizzas and how long the order takes to prepare?
SELECT ro.order_id, COUNT (c.pizza_id) as num_pizza, DATEDIFF(minute, min(c.order_time), ro.pickup_time) AS prepare_time
FROM
  pizza_runner.customer_orders AS c
JOIN pizza_runner.runner_orders AS ro
ON c.order_id =ro.order_id
WHERE ro.cancellation IS Null
GROUP BY ro.order_id, c.order_time, ro.pickup_time
ORDER BY num_pizza DESC;

--4. What was the average distance travelled for each customer?
SELECT runner_id, ROUND(avg(distance), 2) as avg_distance
FROM pizza_runner.runner_orders
GROUP BY runner_id;

--5. What was the difference between the longest and shortest delivery times for all orders?
SELECT (MAX(duration) -MIN(duration)) as dilivery_time_diff
FROM pizza_runner.runner_orders
WHERE duration is NOT Null;

--6. What was the average speed for each runner for each delivery and do you notice any trend for these values?
SELECT runner_id, order_id, ROUND(distance/duration, 2) as speed
FROM pizza_runner.runner_orders
where duration is not Null
ORDER BY runner_id;
-- runner_id 2 has the highest delivery speed, and no.3 runner has the slowest delivery speed

--7. What is the successful delivery percentage for each runner?
SELECT ro.runner_id, COUNT(ro.order_id) AS total_orders,
SUM(CASE WHEN ro.cancellation IS Null then 1 ELSE 0 END) AS sucessful_delivery_order,
CAST(CAST(SUM(CASE WHEN ro.cancellation IS Null then 1 ELSE 0 END) AS DECIMAL(10, 2))/ COUNT(ro.order_id)*100 AS DECIMAL(5, 2)) AS successful_percentage
FROM pizza_runner.runner_orders AS ro
GROUP BY ro.runner_id
ORDER BY ro.runner_id;

/*C. Ingredient Optimisation */
--1.What are the standard ingredients for each pizza?
SELECT prn.pizza_id, t.topping_name
FROM pizza_runner.pizza_recipes_normalized AS prn
JOIN pizza_runner.pizza_toppings as t
ON prn.topping_id=t.topping_id
;
--2.What was the most commonly added extra?
SELECT TOP 1 extras_topping, t.topping_name , COUNT (sub.extras_topping) AS added_times
FROM(
SELECT c.order_id, 
CAST(TRIM(value) as INT) as extras_topping
FROM pizza_runner.customer_orders AS c
CROSS APPLY string_split(c.extras, ',') WHERE c.extras IS NOT Null AND trim(value)<> '') AS sub
JOIN pizza_runner.pizza_toppings as t
ON t.topping_id =sub.extras_topping
GROUP BY  extras_topping, t.topping_name 
ORDER BY added_times DESC
;
--3.What was the most common exclusion?
SELECT TOP 1 exclusions_topping, t.topping_name , COUNT (sub.exclusions_topping) AS excluded_times
FROM(
SELECT c.order_id, 
CAST(TRIM(value) as INT) as exclusions_topping
FROM pizza_runner.customer_orders AS c
CROSS APPLY string_split(c.exclusions, ',') WHERE c.exclusions IS NOT Null AND trim(value)<> '') AS sub
JOIN pizza_runner.pizza_toppings as t
ON t.topping_id =sub.exclusions_topping
GROUP BY  exclusions_topping, t.topping_name 
ORDER BY excluded_times DESC;

--4.Generate an order item for each record in the customers_orders table in the format of one of the following:
--Meat Lovers
--Meat Lovers - Exclude Beef
--Meat Lovers - Extra Bacon
--Meat Lovers - Exclude Cheese, Bacon - Extra Mushroom, Peppers
WITH customer_orders_id AS
(SELECT *,
ROW_NUMBER() OVER(order by c.order_id) as record_id
FROM pizza_runner.customer_orders AS c),

 exclusions AS
(SELECT c.record_id,
' - Exclude ' + STRING_AGG (CAST(t.topping_name AS varchar(25)), ', ') AS exclusion_string
FROM customer_orders_id AS c
CROSS APPLY STRING_SPLIT(c.exclusions, ',') AS s
JOIN pizza_runner.pizza_toppings AS t
ON CAST(TRIM(s.value) as INT) = t.topping_id
WHERE
        c.exclusions IS NOT NULL AND TRIM(s.value) <> ''
    GROUP BY
        c.record_id
),

extras AS
(SELECT c.record_id,
' - Extra ' + STRING_AGG (CAST(t.topping_name AS VARCHAR(25)), ', ') AS extra_string
FROM customer_orders_id AS c
CROSS APPLY STRING_SPLIT(c.extras, ',') AS ex
JOIN pizza_runner.pizza_toppings AS t
ON CAST(TRIM(ex.value) as INT) = t.topping_id
WHERE
        c.extras IS NOT NULL AND TRIM(ex.value) <> ''
    GROUP BY
        c.record_id
)

SELECT c.*, pn.pizza_name + ISNULL(e.exclusion_string, '') + ISNULL(x.extra_string, '') AS order_term_description
FROM customer_orders_id AS c
JOIN pizza_runner.pizza_names AS pn
ON pn.pizza_id =c.pizza_id
LEFT JOIN
    exclusions AS e ON c.record_id = e.record_id 
LEFT JOIN
    extras AS x 
ON c.record_id = x.record_id 
ORDER BY
    c.order_id, c.record_id;

--5.Generate an alphabetically ordered comma separated ingredient list for each pizza order from the customer_orders table and add a 2x in front of any relevant ingredients
--For example: "Meat Lovers: 2xBacon, Beef, ... , Salami"
WITH customer_orders_id AS
(SELECT *,
ROW_NUMBER() OVER(order by c.order_id) as record_id
FROM pizza_runner.customer_orders AS c),

BASE_ingredients AS(
SELECT c.record_id, t.topping_name 
    FROM customer_orders_id AS c
    JOIN pizza_runner.pizza_recipes_normalized pr ON c.pizza_id = pr.pizza_id
    JOIN pizza_runner.pizza_toppings t ON pr.topping_id = t.topping_id
    GROUP BY c.record_id, t.topping_name),

 exclusions AS
(SELECT c.record_id,
t.topping_name 
FROM customer_orders_id AS c
CROSS APPLY STRING_SPLIT(c.exclusions, ',') AS s
JOIN pizza_runner.pizza_toppings AS t
ON CAST(TRIM(s.value) as INT) = t.topping_id
WHERE
        c.exclusions IS NOT NULL AND TRIM(s.value) <> ''
    GROUP BY
        c.record_id, t.topping_name),

extras AS
(SELECT c.record_id,
t.topping_name 
FROM customer_orders_id AS c
CROSS APPLY STRING_SPLIT(c.extras, ',') AS ex
JOIN pizza_runner.pizza_toppings AS t
ON CAST(TRIM(ex.value) as INT) = t.topping_id
WHERE
        c.extras IS NOT NULL AND TRIM(ex.value) <> ''
    GROUP BY
        c.record_id, t.topping_name),

combined_ingredient AS
(SELECT bi.record_id, bi.topping_name 
FROM BASE_ingredients AS bi
EXCEPT
SELECT exc.record_id, exc.topping_name FROM exclusions AS exc
UNION ALL
SELECT ext.record_id, ext.topping_name FROM extras AS ext),

Ingredient_Counts AS (
    SELECT 
        record_id, 
        topping_name, 
        COUNT(*) as cnt
    FROM Combined_Ingredient
    GROUP BY record_id, topping_name
)

SELECT c.order_id, 
    c.customer_id, 
    c.pizza_id,
    c.exclusions,
    c.extras,
    c.order_time, ic.record_id, pn.pizza_name + ': ' + 
    STRING_AGG(
        CASE 
            WHEN ic.cnt > 1 THEN '2x ' + ic.topping_name 
            ELSE ic.topping_name 
        END, 
        ', '
    ) WITHIN GROUP (ORDER BY ic.topping_name) AS full_ingredient_list
FROM customer_orders_id AS c
JOIN Ingredient_Counts AS ic ON c.record_id = ic.record_id
JOIN pizza_runner.pizza_names AS pn
ON pn.pizza_id =c.pizza_id
GROUP BY c.order_id, c.pizza_id, c.customer_id,
    c.exclusions, 
    c.extras,     
    c.order_time,ic.record_id, pn.pizza_name 
ORDER BY c.order_id;

--6.What is the total quantity of each ingredient used in all delivered pizzas sorted by most frequent first?
WITH customer_orders_delivered AS
(SELECT c.*,
ROW_NUMBER() OVER(order by c.order_id) as record_id
FROM pizza_runner.customer_orders AS c Join pizza_runner.runner_orders AS ro
ON c.order_id =ro.order_id WHERE ro.cancellation IS NULL),

BASE_ingredients AS(
SELECT c.record_id, t.topping_name 
    FROM customer_orders_delivered AS c
    JOIN pizza_runner.pizza_recipes_normalized pr ON c.pizza_id = pr.pizza_id
    JOIN pizza_runner.pizza_toppings t ON pr.topping_id = t.topping_id
    GROUP BY c.record_id, t.topping_name),

 exclusions AS
(SELECT c.record_id,
t.topping_name 
FROM customer_orders_delivered AS c
CROSS APPLY STRING_SPLIT(c.exclusions, ',') AS s
JOIN pizza_runner.pizza_toppings AS t
ON CAST(TRIM(s.value) as INT) = t.topping_id
WHERE
        c.exclusions IS NOT NULL AND TRIM(s.value) <> ''
    GROUP BY
        c.record_id, t.topping_name),

extras AS
(SELECT c.record_id,
t.topping_name 
FROM customer_orders_delivered AS c
CROSS APPLY STRING_SPLIT(c.extras, ',') AS ex
JOIN pizza_runner.pizza_toppings AS t
ON CAST(TRIM(ex.value) as INT) = t.topping_id
WHERE
        c.extras IS NOT NULL AND TRIM(ex.value) <> ''
    GROUP BY
        c.record_id, t.topping_name), 

combined_integredients AS(
SELECT bi.record_id, bi.topping_name 
FROM BASE_ingredients AS bi
EXCEPT
SELECT exc.record_id, exc.topping_name FROM exclusions AS exc
UNION ALL
SELECT ext.record_id, ext.topping_name FROM extras AS ext)

SELECT ci.record_id, ci.topping_name, COUNT(ci.topping_name) as total_order
FROM combined_integredients AS ci
GROUP BY ci.record_id, ci.topping_name
ORDER BY total_order DESC;

--D. Pricing and Ratings
--1. If a Meat Lovers pizza costs $12 and Vegetarian costs $10 and there were no charges for changes - how much money has Pizza Runner made so far if there are no delivery fees?
SELECT SUM(price) AS total_revenue 
FROM(
SELECT c.order_id, c.pizza_id,
CASE WHEN c.pizza_id =1 THEN 12
WHEN c.pizza_id=2 THEN 10 END AS price 
FROM pizza_runner.customer_orders AS c Join pizza_runner.runner_orders AS ro
ON c.order_id =ro.order_id WHERE ro.cancellation IS NULL) AS revenue_per_order;

--2. What if there was an additional $1 charge for any pizza extras?
--Add cheese is $1 extra
WITH customer_orders_delivered AS
(SELECT c.*,
ROW_NUMBER() OVER(order by c.order_id) as record_id
FROM pizza_runner.customer_orders AS c Join pizza_runner.runner_orders AS ro
ON c.order_id =ro.order_id WHERE ro.cancellation IS NULL),

extras AS
(SELECT c.record_id,
t.topping_name 
FROM customer_orders_delivered AS c
CROSS APPLY STRING_SPLIT(c.extras, ',') AS ex
JOIN pizza_runner.pizza_toppings AS t
ON CAST(TRIM(ex.value) as INT) = t.topping_id
WHERE
        c.extras IS NOT NULL AND TRIM(ex.value) <> ''
    GROUP BY
        c.record_id, t.topping_name)

SELECT SUM(price) AS totalrevenue_with_extra
FROM
(SELECT c.record_id, c.pizza_id,
CASE WHEN c.pizza_id =1 AND c.extras IS NOT NULL THEN 12 + COUNT(extras.topping_name)
WHEN c.pizza_id=1 AND c.extras IS Null THEN 12
WHEN c.pizza_id=2 AND c.extras IS NULL THEN 10 
WHEN c.pizza_id =2 AND c.extras IS NOT NULL THEN 10 + COUNT(extras.topping_name)END AS price 
FROM  customer_orders_delivered AS c Join pizza_runner.runner_orders AS ro
ON c.order_id =ro.order_id left join extras ON extras.record_id = c.record_id
GROUP BY c.record_id, c.pizza_id, c.extras) AS revenu_with_extra;

--3.The Pizza Runner team now wants to add an additional ratings system that allows customers to rate their runner, 
--how would you design an additional table for this new dataset - generate a schema for this new table and insert your own data 
--for ratings for each successful customer order between 1 to 5.
DROP TABLE IF EXISTS pizza_runner.runner_ratings;
CREATE TABLE pizza_runner.runner_ratings (
rating_id INT IDENTITY(1,1) PRIMARY KEY NOT NULL,
order_id INT NOT NULL,
runner_id INT NOT NULL,
rate_time DATETIME NOT NULL,
rating INT NOT NULL,
feedback varchar(255) Null,
-- Constraint to ensure rating is between 1 and 5
CONSTRAINT CK_RatingValue CHECK (rating BETWEEN 1 AND 5),
   
-- Constraint to prevent duplicate ratings on the same order
CONSTRAINT UQ_OrderRating UNIQUE (order_id)
);

INSERT INTO pizza_runner.runner_ratings(order_id, runner_id, rating, rate_time, feedback)
VALUES 
    (1, 1, 4, GETDATE(), 'Great speed, pizza was hot!'),
    (2, 1, 5, GETDATE(), 'Excellent service, very friendly.'),
    (3, 2, 5, GETDATE(), 'Quick and professional. Highly recommend!'),
    (4, 2, 3, GETDATE(), 'Pizza was a bit cold upon arrival.'),
    (5, 3, 4, GETDATE(), 'Very good, no issues.'),
    (7, 2, 5, GETDATE(), 'Best runner yet, super fast!'),
    (8, 3, 4, GETDATE(), 'Friendly delivery, slightly delayed.'),
    (10, 1, 3, GETDATE(), 'Order was correct, but delivery took longer than expected.');

-- 4.Using your newly generated table - can you join all of the information together to form a table which has the 
--following information for successful deliveries?
--customer_id
--order_id
--runner_id
--rating
--order_time
--pickup_time
--Time between order and pickup
--Delivery duration
--Average speed
--Total number of pizzas
SELECT c.customer_id, ro.order_id, r.runner_id, r.rating, c.order_time,
ro.pickup_time, DATEDIFF(minute, c.order_time, ro.pickup_time) AS 'Time between order and pickup',
ro.duration AS 'Delivery duration', CAST (CAST(ro.distance AS DECIMAL(10, 2))/ ro.duration AS DECIMAL(5, 2)) AS 'Average speed', COUNT(c.pizza_id) AS 'Total number of pizzas'
FROM pizza_runner.runner_orders AS ro
JOIN pizza_runner.customer_orders AS c 
ON ro.order_id=c.order_id
JOIN pizza_runner.runner_ratings AS r
ON ro.order_id=r.order_id
WHERE ro.cancellation IS NULL
GROUP BY 
    c.customer_id, 
    ro.order_id, 
    r.runner_id, 
    r.rating, 
    c.order_time, 
    ro.pickup_time, 
    ro.duration, 
    ro.distance, 
    c.pizza_id
ORDER BY 
   ro.order_id;

--5 If a Meat Lovers pizza was $12 and Vegetarian $10 fixed prices with no cost for extras and each runner is paid $0.30 per kilometre traveled - 
--how much money does Pizza Runner have left over after these deliveries?
WITH revenue_per_order AS (
SELECT ro.order_id, c.pizza_id, ro.distance, count(c.pizza_id) as pizza_num_per_order, 
case when c.pizza_id=1 then 12 * count(c.pizza_id)-0.3*ro.distance
when c.pizza_id=2 then 10 * count(c.pizza_id)-0.3*ro.distance end as revenue
FROM pizza_runner.runner_orders AS ro
JOIN pizza_runner.customer_orders AS c
ON ro.order_id =c.order_id
WHERE ro.cancellation IS NULL
GROUP BY ro.order_id, c.pizza_id, ro.distance)

SELECT SUM(revenue) AS total_reveneu FROM revenue_per_order;

--E. Bonus Questions
--If Danny wants to expand his range of pizzas - how would this impact the existing data design? 
--Write an INSERT statement to demonstrate what would happen if a new Supreme pizza with all the toppings was added to the Pizza Runner menu?

INSERT INTO pizza_runner.pizza_names(pizza_id, pizza_name)
VALUES
(3, 'Supreme');

INSERT INTO pizza_runner.pizza_recipes_normalized(pizza_id, topping_id)
VALUES 
(3, 1), (3, 2), (3, 3), (3, 4), (3, 5), (3, 6), 
(3, 7), (3, 8), (3, 9), (3, 10), (3, 11), (3, 12);

